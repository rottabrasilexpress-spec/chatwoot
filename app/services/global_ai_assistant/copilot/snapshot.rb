# Everything the assistant may know about one conversation, as plain data:
# the client, the profile of the move, the documents and parcels of the hub,
# the labels that exist and every message, with the audios already written out.
module GlobalAiAssistant
  module Copilot
    class Snapshot
      ZONE = 'America/Sao_Paulo'.freeze
      FULL_LIMIT = 130_000
      KEEP_FIRST = 6
      KEEP_LAST = 60
      LONG_MESSAGE = 6_000
      QUOTE_SEPARATOR = /\n-{3,}\s*\n+\s*\*\*Reply:\*\*\s*\n?/
      PLACEHOLDER = /\A(?:\[\s*(?:audio|image|video|document|file|sticker)(?:message)?\s*\]|📁\s*[a-z]+message)\z/i
      FINAL_QUOTE = /\borcamento\s+(?:final|atualizado)\b|\bproposta\s+(?:comercial|final)\b/
      PREQUOTE = /\bpre[-\s]*orcamento\b/
      PROFILE_LABELS = {
        'origin' => 'Origem', 'destination' => 'Destino', 'origin_address' => 'Endereço completo da coleta',
        'destination_address' => 'Endereço completo da entrega', 'move_date' => 'Data da mudança',
        'collection_window' => 'Janela de coleta', 'budget_value' => 'Valor do orçamento', 'driver_value' => 'Valor do motorista (interno)',
        'driver_value_helpers' => 'Valor do motorista com ajudantes (interno)',
        'helpers_origin' => 'Ajudantes na origem', 'helpers_destination' => 'Ajudantes no destino',
        'disassembly_items' => 'Desmontar', 'assembly_items' => 'Montar', 'items' => 'Itens', 'observations' => 'Observações'
      }.freeze
      DOC_NAMES = { 'contract' => 'Contrato', 'service_order' => 'Ordem de serviço', 'inventory' => 'Inventário' }.freeze
      DOC_STATES = {
        'missing' => 'ainda não enviado', 'sending' => 'sendo enviado', 'sent' => 'esperando assinatura', 'viewed' => 'aberto, esperando assinatura',
        'partial' => 'assinado em parte', 'signed' => 'assinado por todos', 'refused' => 'recusado', 'expired' => 'vencido',
        'canceled' => 'cancelado', 'failed' => 'falhou no envio', 'archived' => 'arquivado'
      }.freeze
      ROLES = { 'customer' => 'cliente', 'driver' => 'motorista' }.freeze

      attr_reader :conversation, :user

      def initialize(conversation:, user:)
        @conversation = conversation
        @user = user
      end

      def account
        @conversation.account
      end

      def contact
        @conversation.contact
      end

      def to_h
        @to_h ||= {
          now: Time.current.in_time_zone(ZONE).strftime('%A, %d/%m/%Y %H:%M').then { |text| weekday_pt(text) },
          agent: @user.name, client: client, profile: profile, freights: freights, labels: labels, label_catalog: label_catalog,
          agents: account.users.order(:name).pluck(:name), messages: messages, omitted: omitted
        }
      end

      # The literal text of every message, for searches and to check values.
      def all_messages
        @all_messages ||= load_messages
      end

      def labels
        @conversation.label_list.to_a
      end

      def label_catalog
        @label_catalog ||= account.labels.order(:title).map { |label| { title: label.title, description: label.description.to_s.squish } }
      end

      def pickup
        @pickup ||= @conversation.rotta_pickup || RottaPickup.from_name(@conversation)
      end

      def freight
        RottaHub::Payments.current_freight(contact) || RottaHub::Payments.freights(contact).find { |item| item['status'] == 'active' }
      end

      def profile_values
        value = contact.custom_attributes.to_h[ConversationAi::ProfileService::PROFILE_KEY]
        value.is_a?(Hash) ? value : {}
      end

      private

      def client
        {
          name: contact.name, phone: contact.phone_number, email: contact.email, conversation: @conversation.display_id,
          status: @conversation.status, assignee: @conversation.assignee&.name,
          pickup: pickup && pickup.date_label, delivery: pickup&.delivery_on&.strftime('%d/%m/%Y'), pickup_note: pickup&.note
        }.compact_blank
      end

      def profile
        PROFILE_LABELS.filter_map do |key, name|
          value = profile_values[key]
          value = value.join("\n") if value.is_a?(Array)
          "#{name}: #{value.to_s.strip}" if value.present?
        end
      end

      def freights
        RottaHub::Payments.freights(contact).last(3).map { |item| freight_lines(item) }
      end

      def freight_lines(item)
        docs = DOC_NAMES.filter_map { |key, name| doc_line(name, item.dig('docs', key).to_h) }
        if RottaHub::Cancellation.canceled?(item)
          why = [RottaHub::Cancellation.reason(item), RottaHub::Cancellation.money(item)].compact.join(', ')
          return ["Frete #{item['code']}: o cliente desistiu#{day(item.dig('cancellation', 'at'), ' em ')} (#{why}). Não cobrar nem pedir assinatura", *docs]
        end
        payments = RottaHub::Payments.new(contact, item['id'])
        summary = payments.summary
        parcels = summary['stages'].map do |stage|
          state = if stage['paid']
                    "pago#{day(stage['paid_at'], ' em ')}"
                  else
                    "em aberto#{day(stage['due_date'], ', vence ')}"
                  end
          "#{stage['name']}: #{Wording.brl(stage['due'])} (#{state})"
        end
        ["Frete #{item['code']} (#{item['status']}), coleta#{day(payments.days['collection_date'], ' ')}, entrega#{day(payments.days['delivery_date'], ' ')}", *docs,
         ("Total #{Wording.brl(summary['total'])}, recebido #{Wording.brl(summary['received'])}, falta #{Wording.brl(summary['remaining'])}" if parcels.any?),
         *parcels].compact
      end

      def doc_line(name, doc)
        return if doc.empty?

        pending = Array(doc['signers']).select { |signer| signer['status'] == 'pending' }.map { |signer| ROLES.fetch(signer['role'], signer['role']) }
        text = "#{name}: #{DOC_STATES.fetch(doc['state'], doc['state'])}"
        text += ", falta #{pending.join(' e ')}" if pending.any? && doc['state'] != 'missing'
        text + day(doc['done_at'] || doc['sent_at'], ' em ')
      end

      def day(value, prefix)
        return '' if value.blank?

        parsed = value.to_s.length > 10 ? Time.zone.parse(value.to_s).in_time_zone(ZONE) : Date.iso8601(value.to_s)
        "#{prefix}#{parsed.strftime('%d/%m/%Y')}"
      rescue ArgumentError, TypeError
        ''
      end

      def messages
        selected
      end

      def omitted
        all_messages.size - selected.size
      end

      # The whole conversation nearly always fits. When it does not, the
      # beginning, the end and every quote stay; the model searches the rest.
      def selected
        @selected ||= begin
          total = all_messages.sum { |message| message[:text].length }
          if total <= FULL_LIMIT
            all_messages
          else
            budget = FULL_LIMIT
            keep = all_messages.each_with_index.sort_by { |message, index| [priority(message, index), -index] }.filter_map do |message, index|
              budget -= message[:text].length
              index if budget.positive?
            end.to_set
            all_messages.each_with_index.filter_map { |message, index| message if keep.include?(index) }
          end
        end
      end

      def priority(message, index)
        return 0 if index < KEEP_FIRST || index >= all_messages.size - KEEP_LAST || message[:kind]

        1
      end

      def load_messages
        scope = @conversation.messages.where.not(message_type: %i[activity template]).includes(:attachments).reorder(:created_at, :id)
        scope.filter_map do |message|
          text = body(message)
          next if text.blank?

          { id: message.id, at: message.created_at.in_time_zone(ZONE).strftime('%d/%m/%Y %H:%M'), from: author(message),
            team: !message.incoming?, private: message.private?, kind: kind(message), reply_to: message.content_attributes.to_h['in_reply_to'],
            text: text }.compact
        end
      end

      def body(message)
        return if message.content_attributes.to_h['deleted']

        text = plain(company_text(message), message.attachments.any?)
        text = "#{text.first(LONG_MESSAGE)}\n[...]" if text.length > LONG_MESSAGE
        [text.presence, *message.attachments.map { |file| attachment(file) }].compact.join("\n")
      end

      # Uazapi writes a reply as "> quote --- **Reply:** answer", with the raw
      # JSON of the media when it quotes one, and "[audio]" next to the file.
      def plain(content, attached)
        text = content.strip
        return '' if attached && text.match?(PLACEHOLDER)

        quote, separator, answer = text.partition(QUOTE_SEPARATOR)
        return text if separator.empty?

        quoted = quote.lines.map { |line| line.sub(/\A\s*>\s?/, '').strip }.drop(1).reject(&:empty?).join(' ')
        quoted = 'uma mídia' if quoted.start_with?('{')
        "(respondendo a: #{quoted.first(160)}) #{answer.strip}"
      end

      def attachment(file)
        case file.file_type
        when 'audio'
          said = file.meta.to_h['transcribed_text'].to_s.strip
          said.present? ? "[áudio] #{said}" : '[áudio sem transcrição: use ver_arquivo para ouvir]'
        when 'image' then '[foto: use ver_arquivo para ver]'
        when 'location' then "[localização: #{file.fallback_title}]"
        when 'contact' then "[contato: #{file.fallback_title}]"
        else "[arquivo #{file.file.attached? ? file.file.filename : file.file_type}: use ver_arquivo para ler]"
        end
      end

      # Isabela writes through the same user as Kelvin; how the message left
      # WhatsApp tells them apart.
      def author(message)
        return 'Cliente' if message.incoming?

        name = message.sender.try(:name).presence
        return "Nota interna#{" de #{name}" if name}" if message.private?

        return 'Setor Financeiro (calculadora)' if Wording.finance?(message.content)

        attributes = message.content_attributes.to_h
        if attributes['uazapi_track_source'] == 'chatwoot-human' then "Equipe (#{name || 'Rotta'})"
        elsif attributes['uazapi_was_sent_by_api'] then 'Rotta (Isabela ou sistema)'
        elsif attributes['uazapi_from_me'] then 'Equipe (pelo celular)'
        else 'Rotta'
        end
      end

      # A client may paste the text back: only our messages lose the signature.
      def company_text(message)
        message.incoming? ? message.content.to_s : Wording.unsigned(message.content)
      end

      def kind(message)
        return if message.incoming? || message.private?

        head = Wording.fold(company_text(message).first(260))
        return 'pre' if head.match?(PREQUOTE)

        'final' if head.match?(FINAL_QUOTE) && message.content.to_s.include?('R$')
      end

      def weekday_pt(text)
        names = { 'Monday' => 'segunda-feira', 'Tuesday' => 'terça-feira', 'Wednesday' => 'quarta-feira', 'Thursday' => 'quinta-feira',
                  'Friday' => 'sexta-feira', 'Saturday' => 'sábado', 'Sunday' => 'domingo' }
        text.sub(/\A\w+/) { |name| names.fetch(name, name) }
      end
    end
  end
end
