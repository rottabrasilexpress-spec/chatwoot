require 'json'

# The Pergunte para IA learns from what the team really sent: when an agent
# changes a text it wrote before sending, the difference becomes a rule for
# the next ones. Most edits teach nothing general, and then nothing is saved.
class Rotta::CopilotLearnJob < ApplicationJob
  queue_as :low

  MODEL = 'deepseek/deepseek-v4.1-flash-1214'.freeze
  # A draft put in the message field is usually sent within minutes.
  SENT_WITHIN = 20.minutes
  SAME_TEXT = (0.35..0.97)
  PROMPT = <<~TEXT.freeze
    A IA de uma empresa de mudanças escreveu um texto e a pessoa da equipe mudou antes de enviar ao cliente.
    Descubra se a mudança ensina um jeito de escrever que vale para QUALQUER cliente (tom, tamanho, saudação, palavra evitada, formato).
    Corrigir um dado deste cliente (nome, valor, data, item, endereço) não ensina nada geral. Na dúvida, não ensina.
    Se já houver uma regra parecida na lista, melhore essa e informe o número dela em "substitui".
    Responda só JSON: {"regra": null} ou {"regra": {"titulo": "até 60 letras", "texto": "uma frase, sem dado de cliente", "substitui": null}}
  TEXT

  def perform(message_id, item_id)
    message = CopilotMessage.find_by(id: message_id)
    return unless message

    written, sent = pair(message, item_id)
    return if written.blank? || sent.blank? || !SAME_TEXT.cover?(similarity(written, sent))

    memory = GlobalAiAssistant::Copilot::Memory.new(account: message.account, user: message.copilot_thread.user)
    rule = ask(written, sent, memory.rules)
    return unless rule.is_a?(Hash)

    lesson = GlobalAiAssistant::Copilot::Memory.check(kind: 'regra', title: rule['titulo'], body: rule['texto'], replaces: rule['substitui'])
    memory.save!(lesson, origin: 'edicao', message_id: message.id)
  rescue ArgumentError, JSON::ParserError, GlobalAiAssistant::OpenRouterClient::TimeoutError => e
    Rails.logger.info("[Rotta::CopilotLearn] nada aprendido (#{e.class})")
  end

  private

  # [what the AI wrote, what the client received]
  def pair(message, item_id)
    action = Array(message.message['actions']).find { |item| item['id'] == item_id }
    return [action['original'], action.dig('params', 'text')] if action

    text = Array(message.message['texts']).find { |item| item['id'] == item_id }
    return unless text && text['used_at']

    from = Time.zone.at(text['used_at'])
    thread = message.copilot_thread
    sent = thread.private_conversation.messages.outgoing.where(private: false, sender_type: 'User', sender_id: thread.user_id)
                 .where(created_at: from..(from + SENT_WITHIN)).order(:id).limit(5).pluck(:content).compact
    [text['body'], sent.max_by { |content| similarity(text['body'], content) }]
  end

  # Share of words in common (Jaccard).
  def similarity(one, other)
    first, second = [one, other].map { |text| I18n.transliterate(text.to_s.downcase).scan(/[a-z0-9]+/).to_set }
    return 0 if first.empty? || second.empty?

    (first & second).size.fdiv((first | second).size)
  end

  def ask(written, sent, rules)
    client = GlobalAiAssistant::OpenRouterClient.new(
      api_key: GlobalAiAssistant::ProviderConfig.api_key, api_base: GlobalAiAssistant::ProviderConfig.api_base,
      model: MODEL, reasoning: { effort: 'low', exclude: true }
    )
    data = { regras: rules, texto_da_ia: written.first(4_000), texto_enviado: sent.first(4_000) }
    answer = client.call([{ role: 'system', content: PROMPT }, { role: 'user', content: JSON.generate(data) }])
    JSON.parse(answer[/\{.*\}/m].to_s)['regra']
  end
end
