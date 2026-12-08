class Captain::SummaryService < Captain::BaseTaskService
  pattr_initialize [:account!, :conversation_display_id!]

  def perform
    make_api_call(
      feature: 'editor',
      messages: [
        { role: 'system', content: system_prompt },
        { role: 'user', content: conversation.to_llm_text(include_contact_details: false) }
      ]
    )
  end

  private

  def system_prompt
    <<~PROMPT
      #{rotta_context}

      #{prompt_from_file('summary')}

      FORMATO DA ROTTA (vale acima do formato acima)
      Responda em português do Brasil, em markdown, com estes títulos e só os que tiverem conteúdo:
      **Etapa**: coleta, pré-orçamento, orçamento enviado, negociação, fechamento ou pós-sinal, numa linha.
      **Intenção do cliente**
      **Dados da mudança**: rota, data, itens principais, ajudantes, acessos, montagem e desmontagem, valor e condição de pagamento já enviados pela equipe. Só o que constar na conversa.
      **Resumo da conversa**
      **Pendências e próximo passo**: o que falta e quem precisa agir (cliente ou equipe).
      Destaque em negrito valores, datas e decisões. Não invente dados que não estão na conversa.
    PROMPT
  end

  def event_name
    'summarize'
  end

  def use_account_openai_hook?
    true
  end
end
