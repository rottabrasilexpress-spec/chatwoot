# The two pieces the team sends the most, exactly as they go out today. A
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

      DEFAULTS = { 'Orçamento final' => FINAL_QUOTE, 'Pré-orçamento' => PREQUOTE }.freeze
    end
  end
end
