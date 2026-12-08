class Captain::RewriteService < Captain::BaseTaskService
  pattr_initialize [:account!, :content!, :operation!, { conversation_display_id: nil }]

  TONE_OPERATIONS = %i[casual professional friendly confident straightforward].freeze
  ALLOWED_OPERATIONS = (%i[fix_spelling_grammar fix_spelling_pt_br improve] + TONE_OPERATIONS).freeze

  # Rotta: automatic correction while the agent types a reply to the client.
  PT_BR_SPELLING_PROMPT = <<~PROMPT.freeze
    Você corrige mensagens que um atendente escreve para um cliente no WhatsApp, em português brasileiro.
    Corrija apenas ortografia, acentuação e palavras digitadas erradas (por exemplo: "voce" vira "você", "nao" vira "não", "mudansa" vira "mudança").
    Regras obrigatórias:
    - Não reescreva, não mude o estilo, não troque palavras certas por sinônimos, não acrescente nem remova nada.
    - Mantenha exatamente números, valores, datas, horários, telefones, links, e-mails, emojis, nomes próprios, gírias e abreviações comuns do WhatsApp (vc, pra, tá, ok, blz).
    - Mantenha as quebras de linha, os espaços e a formatação (*negrito*, _itálico_, listas).
    - Mantenha maiúsculas e minúsculas como estão, salvo erro claro de digitação.
    - Se não houver nada a corrigir, devolva o texto exatamente igual.
    Responda somente com o texto corrigido, sem explicação, aspas ou prefixo.
  PROMPT

  def perform
    operation_sym = operation.to_sym
    raise ArgumentError, "Invalid operation: #{operation}" unless ALLOWED_OPERATIONS.include?(operation_sym)

    send(operation_sym)
  end

  TONE_OPERATIONS.each do |tone|
    define_method(tone) do
      call_llm_with_prompt(tone_rewrite_prompt(tone.to_s))
    end
  end

  private

  def fix_spelling_grammar
    call_llm_with_prompt(prompt_from_file('fix_spelling_grammar'))
  end

  def fix_spelling_pt_br
    call_llm_with_prompt(PT_BR_SPELLING_PROMPT)
  end

  # Runs on every typing pause, so it does not spend Captain responses.
  def counts_toward_usage?
    return false if operation.to_s == 'fix_spelling_pt_br'

    super
  end

  def improve
    template = prompt_from_file('improve')

    system_prompt = render_liquid_template(template, {
                                             'conversation_context' => conversation.to_llm_text(include_contact_details: true),
                                             'draft_message' => content
                                           })

    call_llm_with_prompt(system_prompt, content)
  end

  def call_llm_with_prompt(system_content, user_content = content)
    make_api_call(
      feature: 'editor',
      messages: [
        { role: 'system', content: with_rotta_voice(system_content) },
        { role: 'user', content: user_content }
      ]
    )
  end

  # Rotta: rewrites keep the company's voice; the spelling fix stays literal.
  def with_rotta_voice(system_content)
    return system_content if operation.to_s == 'fix_spelling_pt_br'

    "#{rotta_context}

#{system_content}

Escreva em português do Brasil, na voz da Rotta."
  end

  def render_liquid_template(template_content, variables = {})
    Liquid::Template.parse(template_content).render(variables)
  end

  def tone_rewrite_prompt(tone)
    template = prompt_from_file('tone_rewrite')
    render_liquid_template(template, 'tone' => tone)
  end

  def event_name
    operation
  end

  def use_account_openai_hook?
    true
  end
end
