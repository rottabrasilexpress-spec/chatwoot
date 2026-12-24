# Reads the whole conversation of one move whose day passed without anybody
# saying whether it happened. See Rotta::Calendar::Review.
class Rotta::MoveReviewJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    return unless conversation&.rotta_pickup && conversation.label_list.intersect?(Rotta::Calendar::Moves::LABELS)

    # Written before: a reading that fails waits for tomorrow.
    RottaMovePlan.for(conversation).change! { |plan| { watch: plan.watch.merge('reviewed_on' => RottaPickup.today.iso8601) } }
    result = Rotta::Calendar::DateWatch.new(conversation).call(whole: true, patient: false)
    found = Array(result[:decisions]).map { |item| "#{item[:kind]}:#{item[:action]}" }
    Rails.logger.info("[Rotta::MoveReview] conversation_id=#{conversation_id} status=#{result[:status]} found=#{found.join(',')}")
  rescue StandardError => e
    Rails.logger.warn("[Rotta::MoveReview] conversation_id=#{conversation_id} error=#{e.class} #{e.message.to_s.first(120)}")
  end
end
