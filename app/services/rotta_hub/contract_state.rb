# Whether this move has a contract, and whether the client is waiting for one.
#
# 28/12/2026: a client sent everything for the contract, nobody made it, the
# conversation was archived by hand and the assistant kept telling him that the
# pickup was "prevista para amanhã". The label rules, the assistant's briefing
# and the lock before she answers all ask here.
module RottaHub
  class ContractState
    MADE = %w[sending sent viewed partial signed].freeze
    CLOSED_LABELS = %w[clientes-fechados finalizados].freeze
    # What Isabela says once she has every piece of data for the contract.
    REGISTERED = 'setor respons[áa]vel[^.!?]{0,30}(fazer|preparar|montar|emitir) o (seu )?contrato'.freeze
    QUOTE_VALUE = 'R[$][[:space:]]*[0-9]'.freeze
    WINDOW = 60.days
    MESSAGES_READ = 60

    def initialize(conversation)
      @conversation = conversation
      @contact = conversation&.contact
    end

    def made?
      return @made if defined?(@made)

      @made = labels.intersect?(CLOSED_LABELS) || freights.any? { |freight| MADE.include?(freight.dig('docs', 'contract', 'state')) }
    end

    # He sent the data, believes he is closed, and there is no contract.
    def waiting?
      return @waiting if defined?(@waiting)

      @waiting = !made? && data_sent_at.present? && !gave_up?
    end

    # When the assistant told him the contract would be made.
    def data_sent_at
      return @data_sent_at if defined?(@data_sent_at)

      @data_sent_at = messages.where(message_type: :outgoing).where.not(status: :failed)
                              .where('messages.created_at > ?', WINDOW.ago).where('messages.content ~* ?', REGISTERED)
                              .reorder(created_at: :desc, id: :desc).pick(:created_at)
    end

    def quoted?
      messages.where(message_type: :outgoing).where.not(status: :failed).where('messages.content ~* ?', QUOTE_VALUE).exists?
    end

    # The day he wants, as written in the profile ("29/12", "15 a 20/12").
    def wanted_day(today = Time.current.in_time_zone('America/Sao_Paulo').to_date)
      text = @contact&.custom_attributes.to_h['rotta_move_profile'].to_h['move_date'].to_s
      day, month, year = text.match(%r{(\d{1,2})/(\d{1,2})(?:/(\d{4}))?})&.captures
      return unless day

      date = Date.new((year || today.year).to_i, month.to_i, day.to_i)
      # "05/01" written in December is next year's.
      year.nil? && date < today - 180 ? date.next_year : date
    rescue ArgumentError
      nil
    end

    private

    def messages
      NewMove.scope(@conversation.messages, @contact).where(private: false)
    end

    # A client who is moving again: the contract of the move before says nothing.
    def freights
      list = Array(TrailStore.value_for(@contact).to_h['freights']).reject { |freight| Cancellation.canceled?(freight) }
      move = NewMove.current(@contact)
      move ? list.select { |freight| move['freight_id'].present? && freight['id'] == move['freight_id'] } : list
    end

    def gave_up?
      messages.where(message_type: :incoming).where('messages.created_at > ?', data_sent_at)
              .reorder(created_at: :desc, id: :desc).limit(MESSAGES_READ).pluck(:content)
              .any? { |content| Rotta::AutomaticLabels::CaioRules.analyze(content).decline }
    end

    def labels
      @conversation.label_list.map { |label| Rotta::PersonNeeded.canonical(label) }
    end
  end
end
