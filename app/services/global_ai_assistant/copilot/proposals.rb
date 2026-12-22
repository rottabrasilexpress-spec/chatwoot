# Turns what the model asked for into an action the agent can approve: checks
# it against what exists now, writes it in plain words and keeps the state
# from before. Nothing is done here.
#
# An ArgumentError goes back to the model, in words it can act on.
module GlobalAiAssistant
  module Copilot
    class Proposals
      STATUS = { 'aberta' => 'open', 'resolvida' => 'resolved', 'pendente' => 'pending' }.freeze
      STATUS_NAMES = { 'open' => 'Aberta', 'resolved' => 'Resolvida', 'pending' => 'Pendente', 'snoozed' => 'Adiada' }.freeze
      DOCUMENTS = { 'contrato' => 'contract', 'inventario' => 'inventory', 'ordem_servico' => 'service_order' }.freeze
      WINDOWS = {
        'contrato' => 'o contrato', 'inventario' => 'o inventário', 'ordem_servico' => 'a ordem de serviço',
        'financeiro' => 'o financeiro', 'mapa' => 'o mapa da rota', 'perfil' => 'o perfil da mudança'
      }.freeze
      FOLLOW_UPS = { 'cancelar' => 'cancel', 'disparar_agora' => 'dispatch_now', 'adiar' => 'delay', 'antecipar' => 'advance' }.freeze
      PROFILE_FIELDS = Snapshot::PROFILE_LABELS.keys.freeze
      STAGES = %w[sinal coleta entrega].freeze
      MAX_TEXT = 12_000

      def initialize(snapshot)
        @snapshot = snapshot
      end

      def build(name, args)
        action = case name
                 when 'trocar_etiquetas' then labels(args)
                 when 'marcar_datas' then dates(args)
                 when 'enviar_mensagem' then message(args)
                 when 'criar_nota' then note(args)
                 when 'mudar_status' then status(args)
                 when 'renomear_cliente' then rename(args)
                 when 'definir_responsavel' then assignee(args)
                 when 'ligar_desligar_ia' then ai_switch(args)
                 when 'atualizar_perfil' then profile(args)
                 when 'marcar_pagamento' then payment(args)
                 when 'mexer_followup' then follow_up(args)
                 when 'lembrar_assinatura' then reminder(args)
                 when 'fixar_conversa' then following(args)
                 when 'abrir_janela' then window(args)
                 end
        raise ArgumentError, 'Ação desconhecida.' unless action

        { 'id' => SecureRandom.hex(6), 'state' => 'pending' }.merge(action.deep_stringify_keys.compact)
      end

      private

      def conversation = @snapshot.conversation

      def contact = @snapshot.contact

      def labels(args)
        current = @snapshot.labels
        add = find_labels(args['adicionar']) - current
        remove = find_labels(args['remover']) & current
        raise ArgumentError, "As etiquetas já estão assim. Hoje: #{current.join(', ').presence || 'nenhuma'}." if add.empty? && remove.empty?

        closing = add.include?(RottaPickup::CLOSED_LABEL)
        dates = closing ? closing_dates(args) : nil
        catalog = @snapshot.label_catalog.index_by { |label| label[:title] }
        {
          type: 'etiquetas', title: 'Trocar etiquetas', params: { add: add, remove: remove, dates: dates }.compact,
          before: { labels: current }, after: { labels: (current | add) - remove }, note: dates && dates_text(dates),
          warning: label_warning(add, catalog)
        }
      end

      def label_warning(add, catalog)
        descriptions = add.map { |title| catalog.dig(title, :description).to_s }
        return 'Esta etiqueta dispara uma mensagem automática para o cliente na hora.' if descriptions.any? { |text| text.match?(/disparo imediato/i) }

        'Esta etiqueta coloca o cliente na fila de mensagens automáticas.' if descriptions.any? { |text| text.match?(/trilha|reativa|etapa de/i) }
      end

      def find_labels(names)
        Array(names).map do |name|
          title = @snapshot.label_catalog.find { |label| Wording.key(label[:title]) == Wording.key(name) }&.dig(:title)
          raise ArgumentError, "Não existe a etiqueta \"#{name}\". Existem: #{@snapshot.label_catalog.pluck(:title).join(', ')}." unless title

          title
        end.uniq
      end

      def closing_dates(args)
        existing = @snapshot.pickup
        start = date(args['coleta']) || existing&.starts_on
        raise ArgumentError, 'Clientes Fechados precisa da data de coleta. Pergunte a data ao agente antes de propor.' unless start

        check_dates(start: start, finish: date(args['coleta_fim']) || (existing&.ends_on unless args['coleta'].present?),
                    delivery: date(args['entrega']) || existing&.delivery_on)
      end

      def dates(args)
        unless @snapshot.labels.include?(RottaPickup::CLOSED_LABEL)
          raise ArgumentError, 'As datas ficam em Clientes Fechados, e este cliente não tem essa etiqueta. Use trocar_etiquetas com as datas.'
        end

        existing = @snapshot.pickup
        start = date(args['coleta']) || existing&.starts_on
        raise ArgumentError, 'Informe a data de coleta.' unless start

        finish = args['coleta'].present? ? date(args['coleta_fim']) : (date(args['coleta_fim']) || existing&.ends_on)
        values = check_dates(start: start, finish: finish, delivery: date(args['entrega']) || existing&.delivery_on)
        before = existing && { starts_on: existing.starts_on&.iso8601, ends_on: existing.ends_on&.iso8601, delivery_on: existing.delivery_on&.iso8601 }.compact
        raise ArgumentError, 'As datas já são essas.' if before == values

        { type: 'datas', title: 'Mudar as datas', params: values, before: { dates: before, text: before && dates_text(before) },
          after: { text: dates_text(values) } }
      end

      def check_dates(start:, finish:, delivery:)
        raise ArgumentError, 'O fim da janela de coleta não pode ser antes do começo.' if finish && finish < start
        raise ArgumentError, 'A entrega não pode ser antes da coleta.' if delivery && delivery < start

        { starts_on: start.iso8601, ends_on: finish&.iso8601, delivery_on: delivery&.iso8601 }.compact
      end

      def dates_text(values)
        format = ->(value) { Date.iso8601(value).strftime('%d/%m/%Y') }
        values = values.symbolize_keys
        text = "Coleta #{format.call(values[:starts_on])}"
        text += " até #{format.call(values[:ends_on])}" if values[:ends_on]
        text += ", entrega #{format.call(values[:delivery_on])}" if values[:delivery_on]
        text
      end

      def date(value)
        text = value.to_s.strip
        return if text.empty?

        parsed = text.match?(%r{\A\d{2}/\d{2}/\d{4}\z}) ? Date.strptime(text, '%d/%m/%Y') : RottaPickup.parse_date(text)
        parsed || raise(ArgumentError, "Data inválida: #{text}. Use AAAA-MM-DD.")
      rescue Date::Error
        raise ArgumentError, "Data inválida: #{text}. Use AAAA-MM-DD."
      end

      def message(args)
        text = required_text(args['texto'])
        { type: 'mensagem', title: 'Enviar para o cliente', params: { text: Wording.whatsapp(text) },
          note: 'Vai pelo WhatsApp da Rotta. A Isabela pausa para este cliente, como quando você escreve.' }
      end

      def note(args)
        { type: 'nota', title: 'Criar nota interna', params: { text: required_text(args['texto']) }, note: 'O cliente não vê.' }
      end

      def required_text(value)
        text = value.to_s.strip
        raise ArgumentError, 'O texto está vazio.' if text.empty?
        raise ArgumentError, 'O texto é longo demais.' if text.length > MAX_TEXT

        text
      end

      def status(args)
        value = STATUS[args['status'].to_s]
        raise ArgumentError, "Status válidos: #{STATUS.keys.join(', ')}." unless value
        raise ArgumentError, 'A conversa já está com esse status.' if value == conversation.status

        { type: 'status', title: 'Mudar o status', params: { status: value }, before: { status: conversation.status, text: STATUS_NAMES[conversation.status] },
          after: { text: STATUS_NAMES[value] } }
      end

      def rename(args)
        name = args['nome'].to_s.squish
        current = contact.name.to_s.sub(RottaPickup::LEGACY_SUFFIX, '').strip
        raise ArgumentError, 'Informe o nome novo.' if name.empty? || name.length > 120
        raise ArgumentError, 'O cliente já tem esse nome.' if name == current

        { type: 'nome', title: 'Renomear o cliente', params: { name: name }, before: { name: current, text: current }, after: { text: name } }
      end

      def assignee(args)
        wanted = Wording.key(args['agente'])
        agent = @snapshot.account.users.find { |user| Wording.key(user.name) == wanted } ||
                @snapshot.account.users.find { |user| wanted.present? && Wording.key(user.name).start_with?(wanted) }
        raise ArgumentError, "Agentes: #{@snapshot.to_h[:agents].join(', ')}." unless agent
        raise ArgumentError, "#{agent.name} já é o responsável." if conversation.assignee_id == agent.id

        { type: 'responsavel', title: 'Definir responsável', params: { agent_id: agent.id },
          before: { agent_id: conversation.assignee_id, text: conversation.assignee&.name || 'Ninguém' }, after: { text: agent.name } }
      end

      def ai_switch(args)
        on = args['ligar'] == true
        jid = RottaAiStatus::RemoteJid.for(conversation).to_s
        raise ArgumentError, 'Esta conversa não é de um cliente no WhatsApp.' unless jid.match?(/\A\d{10,15}@s\.whatsapp\.net\z/)

        { type: 'ia', title: on ? 'Ligar a Isabela' : 'Desligar a Isabela', params: { state: on ? 'active' : 'blocked' },
          note: on ? 'Ela volta a responder este cliente.' : 'Ela para de responder este cliente até alguém ligar de novo.' }
      end

      def profile(args)
        values = args['campos'].to_h.slice(*PROFILE_FIELDS).transform_values { |value| value.to_s.strip.first(8000) }
        current = @snapshot.profile_values
        values = values.reject { |key, value| value.empty? || value == current[key].to_s }
        raise ArgumentError, "Nada mudaria. Campos: #{PROFILE_FIELDS.join(', ')}." if values.empty?

        { type: 'perfil', title: 'Atualizar o perfil da mudança', params: { fields: values }, before: { fields: values.keys.index_with { |key| current[key] } },
          changes: values.map { |key, value| { label: Snapshot::PROFILE_LABELS[key], from: current[key].to_s.first(400).presence, to: value.first(400) }.compact } }
      end

      def payment(args)
        freight = @snapshot.freight
        raise ArgumentError, 'Este cliente não tem contrato com parcelas no hub.' unless freight && freight['payments'].is_a?(Hash)

        stage = RottaHub::Payments.new(contact, freight['id']).stages.find { |item| item['key'] == args['parcela'].to_s }
        raise ArgumentError, "Parcelas: #{STAGES.join(', ')}." unless stage

        paid = args['paga'] != false
        raise ArgumentError, "#{stage['name']} já está #{paid ? 'paga' : 'em aberto'}." if stage['paid'] == paid

        { type: 'pagamento', title: paid ? 'Marcar parcela como paga' : 'Desfazer pagamento', params: { freight_id: freight['id'], stage: stage['key'], paid: paid },
          before: { paid: stage['paid'], text: stage['paid'] ? 'Paga' : 'Em aberto' }, after: { text: paid ? 'Paga' : 'Em aberto' },
          note: "#{stage['name']}, #{Wording.brl(stage['due'])}. Muda também no hub." }
      end

      def follow_up(args)
        operation = FOLLOW_UPS[args['operacao'].to_s]
        raise ArgumentError, "Operações: #{FOLLOW_UPS.keys.join(', ')}." unless operation

        job = Array(FollowUpAdapter.list['jobs']).find { |item| item['conversation_id'].to_s == conversation.display_id.to_s }
        raise ArgumentError, 'Não há mensagem automática programada para este cliente.' unless job

        hours = args['horas']
        raise ArgumentError, 'Informe em quantas horas.' if %w[delay advance].include?(operation) && hours.to_f <= 0

        names = { 'cancel' => 'Cancelar a mensagem automática', 'dispatch_now' => 'Enviar a mensagem automática agora',
                  'delay' => 'Adiar a mensagem automática', 'advance' => 'Antecipar a mensagem automática' }
        { type: 'followup', title: names[operation], params: { operation: operation, job_id: job['job_id'], hours: hours }.compact,
          note: hours ? "Para daqui a #{hours} horas." : nil }
      end

      def reminder(args)
        key = DOCUMENTS[args['documento'].to_s]
        raise ArgumentError, "Documentos: #{DOCUMENTS.keys.join(', ')}." unless key

        doc = RottaHub::Payments.freights(contact).filter_map { |freight| freight.dig('docs', key) }.find { |item| item['can_remind'] }
        raise ArgumentError, 'Este documento não está esperando assinatura.' unless doc

        { type: 'lembrete', title: "Lembrar de assinar: #{Snapshot::DOC_NAMES[key].downcase}", params: { envelope_id: doc['envelope_id'] },
          note: 'A ClickSign manda o lembrete no WhatsApp de quem ainda não assinou.' }
      end

      def following(args)
        on = args['fixar'] != false
        exists = ConversationFollowing.exists?(account: @snapshot.account, conversation: conversation)
        raise ArgumentError, "A conversa já está #{on ? 'fixada' : 'solta'}." if exists == on

        { type: 'fixar', title: on ? 'Fixar a conversa' : 'Soltar a conversa fixada', params: { on: on } }
      end

      # Opening a window changes nothing: the button just opens it.
      def window(args)
        key = args['janela'].to_s
        raise ArgumentError, "Janelas: #{WINDOWS.keys.join(', ')}." unless WINDOWS.key?(key)

        { type: 'abrir', title: "Abrir #{WINDOWS[key]}", params: { window: key }, state: 'ready' }
      end
    end
  end
end
