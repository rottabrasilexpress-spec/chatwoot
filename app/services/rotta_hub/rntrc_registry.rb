require 'csv'
require 'json'
require 'net/http'

module RottaHub
  # Situacao do transportador no RNTRC, de graca, pela lista aberta da ANTT
  # (dados.antt.gov.br, publicada todo mes). A lista inteira fica numa tabela
  # do banco do chat e e trocada de uma vez quando sai um mes novo. Quando a
  # tabela ainda nao existe, ou o numero nao esta nela, a busca vai a API aberta
  # da ANTT (meses anteriores). Nada encontrado vira "nao encontrado".
  class RntrcRegistry
    PACKAGE_URL = 'https://dados.antt.gov.br/api/3/action/package_show?id=rntrc'.freeze
    DATASTORE_URL = 'https://dados.antt.gov.br/api/3/action/datastore_search'.freeze
    TABLE = 'rotta_rntrc'.freeze
    NEW_TABLE = 'rotta_rntrc_new'.freeze
    META = 'rotta_rntrc_meta'.freeze
    COLUMNS = 'rntrc, nome, situacao, categoria, municipio, uf, desde, situacao_em'.freeze
    MONTHS = %w[jan fev mar abr mai jun jul ago set out nov dez].freeze
    MONTH_NAMES = %w[janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro].freeze
    PACKAGE_KEY = 'rotta_hub:rntrc:package:v1'.freeze
    CHECK_KEY = 'rotta_hub:rntrc:checked:v2'.freeze
    LOCK_KEY = 'rotta_hub:rntrc:importing:v2'.freeze
    PROGRESS_KEY = 'rotta_hub:rntrc:progress:v2'.freeze
    ERROR_KEY = 'rotta_hub:rntrc:error:v2'.freeze
    MIN_ROWS = 500_000

    def self.normalize(value)
      digits = value.to_s.gsub(/\D/, '').sub(/\A0+/, '')
      return nil if digits.empty? || digits.length > 10

      digits.to_i
    end

    def lookup(raw)
      number = self.class.normalize(raw)
      return { 'status' => 'invalid' } unless number

      refresh_in_background
      meta = imported_meta
      return (api_lookup(number) || { 'status' => 'not_found' }).merge('import' => import_state) unless meta

      row = connection.select_one("SELECT #{COLUMNS} FROM #{TABLE} WHERE rntrc = #{number.to_i} LIMIT 1")
      return found(row, meta['label']) if row

      result = { 'status' => 'not_found', 'source' => meta['label'] }
      older = api_lookup(number, skip: meta['resource_id'])
      result['previous'] = older.slice('situacao', 'source') if older
      result
    rescue StandardError => e
      Rails.logger.warn("[RottaHub] rntrc lookup: #{e.class} #{e.message.to_s.first(80)}")
      { 'status' => 'error' }
    end

    def import(resource)
      rows = 0
      Rails.cache.delete(ERROR_KEY)
      ActiveRecord::Base.connection_pool.with_connection do |conn|
        # The chat caps every statement at a few seconds; the monthly load
        # takes minutes, so this connection lifts the cap and puts it back.
        previous_timeout = conn.select_value('SHOW statement_timeout')
        conn.execute('SET statement_timeout = 0')
        import_rows(conn, resource) { |count| rows = count }
      ensure
        conn.execute("SET statement_timeout = #{conn.quote(previous_timeout || '14s')}")
      end
      Rails.logger.info("[RottaHub] rntrc: #{rows} transportadores (#{resource['label']})")
      rows
    end

    def import_rows(conn, resource)
      rows = 0
      begin
        conn.execute("DROP TABLE IF EXISTS #{NEW_TABLE}")
        conn.execute("CREATE TABLE #{NEW_TABLE} (rntrc bigint NOT NULL, nome text, situacao text, categoria text, " \
                     'municipio text, uf text, desde text, situacao_em text)')
        raw = conn.raw_connection
        raw.copy_data("COPY #{NEW_TABLE} (#{COLUMNS}) FROM STDIN WITH (FORMAT csv)") do
          each_row(resource['url']) do |fields|
            number = self.class.normalize(fields[1])
            next unless number

            values = [fields[0], fields[3], fields[5], fields[7], fields[8], fields[2], fields[10]]
            raw.put_copy_data("#{number},#{values.map { |value| quote(value) }.join(',')}\n")
            rows += 1
            if (rows % 100_000).zero?
              Rails.cache.write(PROGRESS_KEY, rows, expires_in: 2.hours)
              Thread.pass
            end
          end
        end
        raise "lista curta: #{rows} linhas" if rows < MIN_ROWS

        conn.execute("CREATE INDEX #{NEW_TABLE}_idx ON #{NEW_TABLE} (rntrc)")
        conn.execute("CREATE TABLE IF NOT EXISTS #{META} (id integer PRIMARY KEY, resource_id text, label text, " \
                     'row_count integer, imported_at timestamptz)')
        conn.transaction do
          conn.execute("DROP TABLE IF EXISTS #{TABLE}")
          conn.execute("ALTER TABLE #{NEW_TABLE} RENAME TO #{TABLE}")
          conn.execute("ALTER INDEX #{NEW_TABLE}_idx RENAME TO #{TABLE}_idx")
          conn.execute("DELETE FROM #{META}")
          conn.execute("INSERT INTO #{META} (id, resource_id, label, row_count, imported_at) VALUES " \
                       "(1, #{conn.quote(resource['id'])}, #{conn.quote(resource['label'])}, #{rows.to_i}, now())")
        end
      end
      yield rows
    end

    def import_state
      {
        'running' => importing?,
        'rows' => Rails.cache.read(PROGRESS_KEY).to_i,
        'error' => Rails.cache.read(ERROR_KEY)
      }.compact
    end

    # The newest monthly list, then the older ones.
    def package_resources
      Rails.cache.fetch(PACKAGE_KEY, expires_in: 6.hours) do
        response = HTTParty.get(PACKAGE_URL, timeout: 8)
        raise "ANTT #{response.code}" unless response.code == 200

        list = JSON.parse(response.body).dig('result', 'resources') || []
        list.filter_map { |item| resource_of(item) }.sort_by { |item| -item['key'] }
      end
    end

    private

    def connection
      ActiveRecord::Base.connection
    end

    def importing?
      Rails.cache.read(LOCK_KEY).present?
    end

    # Once every few hours: a new month on dados.antt.gov.br is imported in
    # the background, and lookups keep using the old list meanwhile.
    def refresh_in_background
      return if Rails.cache.read(CHECK_KEY)

      Rails.cache.write(CHECK_KEY, true, expires_in: 6.hours)
      latest = package_resources.first
      return unless latest
      return if imported_meta&.dig('resource_id') == latest['id']
      return unless Rails.cache.write(LOCK_KEY, true, expires_in: 45.minutes, unless_exist: true)

      Thread.new do
        Rails.application.executor.wrap { import(latest) }
      rescue StandardError => e
        Rails.logger.warn("[RottaHub] rntrc import: #{e.class} #{e.message.to_s.first(120)}")
        Rails.cache.write(ERROR_KEY, "#{e.class}: #{e.message.to_s.first(160)}", expires_in: 1.day)
      ensure
        Rails.cache.delete(LOCK_KEY)
      end
    rescue StandardError => e
      Rails.logger.warn("[RottaHub] rntrc refresh: #{e.class} #{e.message.to_s.first(80)}")
    end

    def imported_meta
      ready = connection.select_value("SELECT to_regclass('#{META}') IS NOT NULL AND to_regclass('#{TABLE}') IS NOT NULL")
      return nil unless [true, 't'].include?(ready)

      connection.select_one("SELECT resource_id, label, row_count FROM #{META} WHERE id = 1")
    end

    # Free fallback: the same official list, month by month, on the ANTT API.
    def api_lookup(number, skip: nil)
      resources = package_resources.select { |item| item['datastore'] && item['id'] != skip }.first(2)
      resources.each do |resource|
        record = datastore_record(resource['id'], number)
        next unless record

        return found(
          {
            'rntrc' => number, 'nome' => record['nome_transportador'], 'situacao' => record['situacao_rntrc'],
            'categoria' => record['categoria_transportador'], 'municipio' => record['municipio'], 'uf' => record['uf'],
            'desde' => br_date(record['data_primeiro_cadastro']), 'situacao_em' => br_date(record['data_situacao_rntrc'])
          },
          resource['label'],
          'api'
        )
      end
      nil
    rescue StandardError => e
      Rails.logger.warn("[RottaHub] rntrc api: #{e.class} #{e.message.to_s.first(80)}")
      nil
    end

    def datastore_record(resource_id, number)
      response = HTTParty.get(
        DATASTORE_URL,
        query: { resource_id: resource_id, filters: { numero_rntrc: number }.to_json, limit: 1 },
        timeout: 4
      )
      return nil unless response.code == 200

      JSON.parse(response.body).dig('result', 'records', 0)
    rescue StandardError
      nil
    end

    def found(row, label, origin = 'list')
      {
        'status' => 'found',
        'rntrc' => row['rntrc'].to_s.rjust(9, '0'),
        'situacao' => row['situacao'].to_s.strip.upcase,
        'categoria' => row['categoria'].to_s.strip,
        'nome' => row['nome'].to_s.delete("'").strip,
        'municipio' => row['municipio'].to_s.strip,
        'uf' => row['uf'].to_s.strip,
        'desde' => row['desde'].to_s,
        'situacao_em' => row['situacao_em'].to_s,
        'source' => label,
        'origin' => origin
      }
    end

    def resource_of(item)
      match = item['name'].to_s.strip.downcase.match(/\A([a-z]{3})(\d{2})\b/)
      return nil unless match && item['url'].to_s.downcase.end_with?('.csv')

      month = MONTHS.index(match[1])
      return nil unless month

      year = 2000 + match[2].to_i
      {
        'id' => item['id'], 'url' => item['url'], 'key' => (year * 100) + month + 1,
        'label' => "#{MONTH_NAMES[month]} de #{year}", 'datastore' => item['datastore_active'] == true
      }
    end

    def br_date(value)
      match = value.to_s.match(/\A(\d{4})-(\d{2})-(\d{2})/)
      match ? "#{match[3]}/#{match[2]}/#{match[1]}" : value.to_s
    end

    def quote(value)
      "\"#{value.to_s.gsub('"', '""')}\""
    end

    # Reads the CSV (Latin-1, ";", every field in quotes) as it downloads, so
    # the 165 MB file never sits in memory.
    def each_row(url, &block)
      uri = URI(url)
      buffer = +''
      pending = +''
      header = true
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 20, read_timeout: 120) do |http|
        http.request(Net::HTTP::Get.new(uri)) do |response|
          raise "download #{response.code}" unless response.code == '200'

          response.read_body do |chunk|
            buffer << chunk.force_encoding(Encoding::ISO_8859_1).encode(Encoding::UTF_8)
            while (index = buffer.index("\n"))
              pending << buffer.slice!(0..index)
              fields = parse_line(pending)
              if fields.nil?
                pending = +'' if pending.length > 4000
                next
              end

              pending = +''
              if header
                header = false
                next
              end
              block.call(fields)
            end
          end
        end
      end
      pending << buffer
      fields = pending.strip.empty? ? nil : parse_line(pending)
      block.call(fields) if fields && !header
    end

    def parse_line(text)
      line = text.chomp
      if line.start_with?('"') && line.end_with?('"') && !line.include?('""')
        fields = line[1..-2].split('";"', -1)
        return fields if fields.length == 11
      end
      fields = CSV.parse_line(line, col_sep: ';')
      fields && fields.length >= 11 ? fields : nil
    rescue CSV::MalformedCSVError
      nil
    end
  end
end
