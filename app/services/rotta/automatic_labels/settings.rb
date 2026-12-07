class Rotta::AutomaticLabels::Settings
  KEYS = %w[first_contact kelvin caio_attention rejection_archive].freeze
  # A key never saved follows another one.
  FOLLOWS = { 'rejection_archive' => 'caio_attention' }.freeze

  def self.for(account)
    raw = account.rotta_automatic_labels.is_a?(Hash) ? account.rotta_automatic_labels : {}
    KEYS.index_with do |key|
      value = raw.key?(key) || !FOLLOWS.key?(key) ? raw[key] : raw[FOLLOWS[key]]
      ActiveModel::Type::Boolean.new.cast(value)
    end
  end

  def self.update(account, values)
    current = self.for(account)
    permitted = values.to_h.stringify_keys.slice(*KEYS)
    account.update!(rotta_automatic_labels: current.merge(permitted.transform_values { |value| ActiveModel::Type::Boolean.new.cast(value) }))
    self.for(account)
  end
end
