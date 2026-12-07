# The one rule for "this message is a pre-quote", which puts the conversation
# in KELVIN.
#
# It must stay identical to the "Detectar bloco PRÉ-ORÇAMENTO" node of the n8n
# workflow "ROTTA — KELVIN automático" (detector v4), which puts the same
# label on the WhatsApp chat and hands the pre-quote to the calculator. If one
# changes, change the other, or a client gets KELVIN in one place only.
#
# A pre-quote is a PRÉ-ORÇAMENTO heading followed, in the same block, by
# Origem, Destino and Inventário (or Itens / Lista de itens), each with a
# value. Team, services and payment may be missing: the calculator asks for
# what is left.
class Rotta::AutomaticLabels::PreBudgetDetector
  HEADER = /PRE\s*[-\s]\s*ORCAMENTO|PREORCAMENTO/
  ORIGIN = /\bORIGEM(?:\s+DA\s+MUDANCA)?\s*[:\-]\s*(.*?)(?=\bDESTINO(?:\s+DA\s+MUDANCA)?\s*[:\-])/m
  DESTINATION = /
    \bDESTINO(?:\s+DA\s+MUDANCA)?\s*[:\-]\s*(.*?)
    (?=\b(?:INVENTARIO|ITENS|LISTA\s+DE\s+ITENS)\b|\bEQUIPE\b|\bAJUDANTES?\b)
  /mx
  INVENTORY = /
    \b(?:INVENTARIO|ITENS|LISTA\s+DE\s+ITENS)\b\s*[:\-]?\s*(.*?)
    (?=\bEQUIPE\b|\bAJUDANTES?\b|\bSERVICOS?\b|\bPAGAMENTO\b|\z)
  /mx

  def self.match?(content)
    new(content).match?
  end

  def initialize(content)
    @text = fold(content)
  end

  def match?
    blocks.any? { |block| complete?(block.tr('*_~', '   ')) }
  end

  private

  # Each heading starts a block that runs to the next heading.
  def blocks
    starts = []
    @text.scan(HEADER) { starts << Regexp.last_match.begin(0) }
    starts.each_with_index.map { |start, i| @text[start...(starts[i + 1] || @text.length)] }
  end

  def complete?(block)
    [ORIGIN, DESTINATION, INVENTORY].all? { |pattern| value?(block.match(pattern)) }
  end

  def value?(match)
    match.present? && match[1].to_s.match?(/[\p{L}\p{N}]/)
  end

  # Accents off, one kind of dash, single spaces, upper case.
  def fold(content)
    content.to_s
           .gsub(/[​-‍﻿]/, '')
           .unicode_normalize(:nfkd)
           .gsub(/\p{M}/, '')
           .tr("‐‑‒–—−", '------')
           .gsub(/\r\n?/, "\n")
           .gsub(/[ \t]+/, ' ')
           .upcase
           .strip
  end
end
