# frozen_string_literal: true

# Rotta: installation_config.yml seeds rows such as GOOGLE_OAUTH_CLIENT_ID with
# an empty value. GlobalConfigService then finds that empty row and never
# copies the value from ENV, so settings given only as environment variables
# (Easypanel) were ignored. Fill an empty row from ENV when ENV has a value.
Rails.application.config.to_prepare do
  GlobalConfigService.singleton_class.prepend(Module.new do
    def load(config_key, default_value)
      value = super
      return value if value.present?

      env_value = ENV.fetch(config_key, nil)
      return value if env_value.blank?

      row = InstallationConfig.find_by(name: config_key)
      return value if row.nil? || row.value.present?

      row.update!(value: env_value)
      GlobalConfig.clear_cache
      env_value
    end
  end)
end
