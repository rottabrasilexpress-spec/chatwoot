# What the model can call. The names and descriptions are part of the prompt:
# they say when to use each one, so the instructions stay short.
module GlobalAiAssistant
  module Copilot
    module Tools
      module_function

      READ = %w[procurar_na_conversa ver_arquivo ver_cubagem calcular_volume ver_followup].freeze
      OUTPUT = %w[entregar_texto aprender].freeze

      def text(description, **extra) = { type: 'string', description: description }.merge(extra)

      def list(description) = { type: 'array', items: { type: 'string' }, description: description }

      def tool(name, description, properties = {}, required = [])
        { type: 'function', function: { name: name, description: description,
                                        parameters: { type: 'object', properties: properties, required: required } } }
      end

      def all
        @all ||= read_tools + output_tools + action_tools
      end

      def read_tools
        [
          tool('procurar_na_conversa',
               'Procura mensagens desta conversa por palavras ou por período e devolve o texto inteiro. Use quando o contexto avisar que faltam mensagens.',
               { palavras: list('Palavras ou trechos; basta um deles aparecer.'), de: text('Data inicial, AAAA-MM-DD.'), ate: text('Data final, AAAA-MM-DD.') }),
          tool('ver_arquivo',
               'Olha uma foto ou PDF, ou ouve um áudio sem transcrição desta conversa, e responde à sua pergunta sobre ele. Use quando a resposta depende do que está no arquivo.',
               { mensagem_id: { type: 'integer', description: 'O número da mensagem do arquivo.' }, pergunta: text('O que você precisa saber do arquivo.') },
               %w[mensagem_id pergunta]),
          tool('ver_cubagem', 'Traz a cubagem (m³), o veículo e a lista do último orçamento feito na calculadora para este cliente.'),
          tool('calcular_volume',
               'Calcula o volume em m³ de uma ou duas listas pelo catálogo da calculadora. Com duas listas e o valor atual, dá também a variação e o valor proporcional. ' \
               'Use para simular reajuste ou comparar listas; nunca faça essa conta de cabeça.',
               { itens: list('A lista atual, um item por linha: "[02] Cadeiras".'), itens_antes: list('A lista antiga, se for comparar.'),
                 valor_atual: { type: 'number', description: 'Valor do orçamento atual em reais, se for simular.' } }, %w[itens]),
          tool('ver_followup', 'Mostra a mensagem automática programada para este cliente: qual é e quando sai.')
        ]
      end

      def output_tools
        [
          tool('entregar_texto',
               'Entrega uma peça pronta e completa: mensagem para o cliente, orçamento, pré-orçamento, resumo do frete, lista. Aparece num cartão com botões de copiar e ' \
               'pôr no campo de mensagem. Use sempre que pedirem para mandar, montar, escrever, reescrever, preencher ou formatar algo. Nunca deixe a peça só na resposta.',
               { titulo: text('Curto: "Orçamento final", "Resposta sobre o elevador".'),
                 para: { type: 'string', enum: %w[cliente equipe], description: 'cliente: será enviado no WhatsApp. equipe: uso interno.' },
                 texto: text('A peça inteira, com as quebras de linha. Para o cliente, formato do WhatsApp: *negrito*, _itálico_, sem # nem **.') }, %w[titulo para texto]),
          tool('aprender',
               'Guarda para sempre algo que a equipe ensinou sobre como VOCÊ deve trabalhar. Use quando o agente corrigir você, disser "sempre", "nunca", "a partir de agora", ' \
               '"prefiro", ou passar um modelo de texto. Nunca guarde fato de um cliente (nome, telefone, endereço, valor, data).',
               { tipo: { type: 'string', enum: %w[regra modelo], description: 'regra: como agir. modelo: um texto padrão para reutilizar.' },
                 titulo: text('Até 60 caracteres.'), texto: text('A regra em uma ou duas frases que valham para qualquer cliente, ou o modelo inteiro com [CAMPOS] no lugar dos dados.'),
                 substitui: { type: 'integer', description: 'O número da regra que esta corrige, se já existir uma parecida.' } }, %w[tipo titulo texto])
        ]
      end

      # Every one of these waits for the agent to approve on the card.
      def action_tools
        [
          tool('trocar_etiquetas',
               'Propõe adicionar e remover etiquetas desta conversa numa ação só. Trocar de etapa é remover a etapa atual e adicionar a nova. ' \
               'Para clientes-fechados informe a data de coleta se ela ainda não estiver marcada.',
               { adicionar: list('Nomes exatos das etiquetas.'), remover: list('Nomes exatos das etiquetas.'), coleta: text('AAAA-MM-DD, só com clientes-fechados.'),
                 coleta_fim: text('AAAA-MM-DD, fim da janela.'), entrega: text('AAAA-MM-DD.') }),
          tool('marcar_datas', 'Propõe mudar as datas de coleta e entrega de quem está em clientes-fechados.',
               { coleta: text('AAAA-MM-DD.'), coleta_fim: text('AAAA-MM-DD, se for uma janela.'), entrega: text('AAAA-MM-DD.') }),
          tool('enviar_mensagem',
               'Propõe enviar uma mensagem ao cliente. Só quando o agente mandar enviar ("manda para ele", "avisa o cliente", "responde que"). ' \
               'Se ele só pediu um texto, use entregar_texto.', { texto: text('A mensagem exata, no formato do WhatsApp.') }, %w[texto]),
          tool('criar_nota', 'Propõe uma nota interna nesta conversa.', { texto: text('A nota.') }, %w[texto]),
          tool('mudar_status', 'Propõe mudar o status da conversa.', { status: { type: 'string', enum: Proposals::STATUS.keys } }, %w[status]),
          tool('renomear_cliente', 'Propõe trocar o nome do cliente. Use o nome que o agente disser.', { nome: text('O nome novo, sem datas.') }, %w[nome]),
          tool('definir_responsavel', 'Propõe passar a conversa para alguém da equipe.', { agente: text('Nome do agente.') }, %w[agente]),
          tool('ligar_desligar_ia', 'Propõe ligar ou desligar a Isabela, a IA que responde os clientes, só para este cliente.',
               { ligar: { type: 'boolean' } }, %w[ligar]),
          tool('atualizar_perfil', 'Propõe corrigir campos do perfil da mudança (rota, endereços, data, valor, itens, montagem, observações). Mande o conteúdo inteiro de cada campo.',
               { campos: { type: 'object', description: 'Só os campos que mudam.',
                           properties: Proposals::PROFILE_FIELDS.index_with { |key| text(Snapshot::PROFILE_LABELS[key]) } } }, %w[campos]),
          tool('marcar_pagamento', 'Propõe marcar uma parcela do cliente como paga, ou desfazer. Muda também no hub.',
               { parcela: { type: 'string', enum: Proposals::STAGES }, paga: { type: 'boolean', description: 'false para desfazer.' } }, %w[parcela]),
          tool('mexer_followup', 'Propõe cancelar, disparar agora, adiar ou antecipar a mensagem automática programada para este cliente.',
               { operacao: { type: 'string', enum: Proposals::FOLLOW_UPS.keys }, horas: { type: 'number', description: 'Para adiar ou antecipar: daqui a quantas horas.' } }, %w[operacao]),
          tool('lembrar_assinatura', 'Propõe que a ClickSign lembre quem ainda não assinou um documento.',
               { documento: { type: 'string', enum: Proposals::DOCUMENTS.keys } }, %w[documento]),
          tool('fixar_conversa', 'Propõe fixar a conversa no topo da lista, ou soltar.', { fixar: { type: 'boolean' } }, %w[fixar]),
          tool('abrir_janela', 'Oferece um botão que abre uma janela do chat deste cliente. Use quando pedirem para abrir, criar ou enviar contrato, inventário ou ordem de serviço, ver o financeiro, o mapa ou o perfil.',
               { janela: { type: 'string', enum: Proposals::WINDOWS.keys } }, %w[janela])
        ]
      end
    end
  end
end
