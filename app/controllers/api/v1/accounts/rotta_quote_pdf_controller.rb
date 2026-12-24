# Aba PDF: organiza com IA um orçamento colado fora do padrão. O PDF em si é
# montado no navegador (app/javascript/dashboard/routes/dashboard/quotePdf).
class Api::V1::Accounts::RottaQuotePdfController < Api::V1::Accounts::BaseController
  def normalize
    text = params.require(:text).to_s
    render json: { text: ::Rotta::QuotePdfNormalizer.new.call(text) }
  rescue ActionController::ParameterMissing
    render json: { error: 'Cole o texto do orçamento.' }, status: :unprocessable_entity
  rescue ::Rotta::QuotePdfNormalizer::InventedValueError => e
    Rails.logger.warn("[RottaQuotePdf] #{e.message}")
    render json: { error: 'A IA mudou valores do orçamento. Confira o texto e tente de novo.' }, status: :unprocessable_entity
  rescue ::Rotta::QuotePdfNormalizer::Error => e
    Rails.logger.error("[RottaQuotePdf] #{e.message}")
    render json: { error: 'Não foi possível organizar o texto com IA agora.' }, status: :failed_dependency
  rescue StandardError => e
    Rails.logger.error("[RottaQuotePdf] #{e.class}: #{e.message}")
    render json: { error: 'Não foi possível organizar o texto com IA agora.' }, status: :failed_dependency
  end
end
