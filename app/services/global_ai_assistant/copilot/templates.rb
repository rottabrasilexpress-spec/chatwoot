# The pieces the team asks for the most, exactly as they go out today. A
# model saved by the team with the same title takes the place of these.
module GlobalAiAssistant
  module Copilot
    module Templates
      FINAL_QUOTE = <<~TEXT.strip.freeze
        *ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS*
        ╭──────────────────────╮
        │    IDENTIFICAÇÃO     │
        ╰──────────────────────╯
        👤 *CLIENTE:* [NOME]
        ╭──────────────────────╮
        │  ROTA E ATENDIMENTO  │
        ╰──────────────────────╯
        📍 *ORIGEM: [CIDADE/ESTADO]*
        📍 *DESTINO: [CIDADE/ESTADO]*
        🗓️ *COLETA: [DATA ou A combinar]*
        🚚 *MODALIDADE:* Aproveitamento Logístico
        ╭──────────────────────╮
        │    INVESTIMENTO      │
        ╰──────────────────────╯
        💰 *OPÇÕES DE INVESTIMENTO*
        🚚 *OPÇÃO 1: TRANSPORTE + SERVIÇOS*
        (Inclui: Transporte, Ajudantes ([TOTAL]), Montagem/desmontagem)
        *Valor:* ✅ *R$ [VALOR]*

        --------------------------

        🚚 *OPÇÃO 2: SOMENTE TRANSPORTE*
        (O cliente se responsabiliza por: carga e descarga)
        *Valor:* ✅ *R$ [VALOR]*
        💳 Parcelamos em até 12x no cartão de crédito
        ╭──────────────────────╮
        │      SERVIÇOS        │
        ╰──────────────────────╯
        👷 *AJUDANTES:* ✅ Incluso | TOTAL: [N] | ORIGEM: [N] | DESTINO: [N]
        🛠️ *MONTAGEM/DESMONTAGEM:* ✅ Incluso: [MÓVEIS PELO NOME] (ou ❌ Não contratado)
        ╭──────────────────────╮
        │      INVENTÁRIO      │
        ╰──────────────────────╯
        • [01] [ITEM]
        ╭──────────────────────╮
        │    DADOS OFICIAIS    │
        ╰──────────────────────╯
        🌐 SITE: www.rottabrasilexpress.com.br
        📸 INSTAGRAM: www.instagram.com/rotta.brasil.express/
        @rotta.brasil.express
        ⚠️ *VALIDADE:* Uma semana corrida (7 dias)
        ⚠️ *ATENDIMENTO:* conforme disponibilidade operacional
        ⚠️ *FORMALIZAÇÃO CONTRATUAL:* após aprovação
      TEXT

      PREQUOTE = <<~TEXT.strip.freeze
        ━━━━━━━━━━━━━
        🚚 *PRÉ-ORÇAMENTO — ROTTA BRASIL EXPRESS*
        ━━━━━━━━━━━━━
        *Cliente:* [NOME]
        🗓️ *Data:* [DATA ou A combinar]
        ━━━━━━━━━━━━━
        📍 *ROTA*
        📍 *Origem:* [CIDADE/ESTADO]
        📍 *Destino:* [CIDADE/ESTADO]
        ━━━━━━━━━━━━━
        📦 *INVENTÁRIO*
        - [1] [ITEM]
        ━━━━━━━━━━━━━
        👷 *EQUIPE (AJUDANTES)*
        💪 *Carga (origem):* [N]
        💪 *Descarga (destino):* [N]
        ━━━━━━━━━━━━━
        🔧 *SERVIÇOS*
        🪛 *Desmontagem:* ✅ SIM → [MÓVEIS] (ou NÃO)
        🪛 *Montagem:* ✅ SIM → [MÓVEIS] (ou NÃO)
        ━━━━━━━━━━━━━
        *ACESSOS*
        *Origem:* [CASA/APTO, ANDAR, ELEVADOR]
        *Destino:* [CASA/APTO, ANDAR, ELEVADOR]
        ━━━━━━━━━━━━━
        *PAGAMENTO*
        - 20% sinal (agendamento)
        - 40% na carga
        - 40% na entrega
        ━━━━━━━━━━━━━
      TEXT

      # For the team: everything about the move at a glance.
      SUMMARY = <<~TEXT.strip.freeze
        *RESUMO DO FRETE*
        👤 [NOME]
        📍 *Origem:* [CIDADE/UF] ([CASA/APTO, ANDAR, ELEVADOR])
        📍 *Destino:* [CIDADE/UF] ([CASA/APTO, ANDAR, ELEVADOR])
        🗓️ *Coleta:* [DATA]
        📦 *Cubagem:* [M³ E VOLUMES]
        👷 *Ajudantes:* [N] na origem, [N] no destino
        🔧 *Desmontar:* [MÓVEIS ou nada]
        🔧 *Montar:* [MÓVEIS ou nada]
        💰 *Valor:* [VALOR ATUAL E O QUE JÁ FOI PAGO]
        📋 *Itens:* [LISTA EM UMA LINHA, COM QUANTIDADES]
      TEXT

      DEFAULTS = { 'Orçamento final' => FINAL_QUOTE, 'Pré-orçamento' => PREQUOTE, 'Resumo do frete' => SUMMARY }.freeze
    end
  end
end
