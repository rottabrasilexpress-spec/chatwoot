class Captain::ReplySuggestionService < Captain::BaseTaskService
  pattr_initialize [:account!, :conversation_display_id!, :user!]

  def perform
    make_api_call(
      feature: 'editor',
      messages: [
        { role: 'system', content: system_prompt },
        { role: 'user', content: formatted_conversation }
      ]
    )
  end

  private

  def system_prompt
    template = prompt_from_file('reply')
    <<~PROMPT
      #{rotta_context}

      #{render_liquid_template(template, prompt_variables)}

      REGRAS DA ROTTA PARA ESTA SUGESTÃO
      - Escreva a próxima mensagem que #{user.name} vai mandar ao cliente, em português do Brasil, na voz da Rotta.
      - Leia a conversa inteira antes: responda à última mensagem do cliente sem perguntar de novo o que ele já informou.
      - "Bot" é a Isabela. "Support Agent" é a equipe. Siga o que a equipe já combinou.
      - Se a resposta depende de um valor, data ou confirmação que ainda não está na conversa, diga que vai verificar com o setor responsável, sem inventar.
      - Saída: somente o texto da mensagem, pronto para o agente revisar, sem aspas nem explicação.
    PROMPT
  end

  def prompt_variables
    {
      'channel_type' => conversation.inbox.channel_type,
      'agent_name' => user.name,
      'agent_signature' => user.message_signature.presence
    }
  end

  def render_liquid_template(template_content, variables = {})
    Liquid::Template.parse(template_content).render(variables)
  end

  def formatted_conversation
    labels = conversation.label_list.join(', ').presence || 'nenhuma'
    "Etiquetas da conversa (etapa interna, não citar ao cliente): #{labels}

"       "#{LlmFormatter::ConversationLlmFormatter.new(conversation).format(token_limit: TOKEN_LIMIT)}"
  end

  def event_name
    'reply_suggestion'
  end

  def use_account_openai_hook?
    true
  end
end

Captain::ReplySuggestionService.prepend_mod_with('Captain::ReplySuggestionService')
