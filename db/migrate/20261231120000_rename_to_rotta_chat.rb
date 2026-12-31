# The chat is called RottaChat from now on. The logos stay as they are.
class RenameToRottaChat < ActiveRecord::Migration[7.1]
  NAMES = %w[INSTALLATION_NAME BRAND_NAME].freeze

  def up
    rename_to('RottaChat')
  end

  def down
    rename_to('RottaWoot')
  end

  private

  def rename_to(value)
    NAMES.each do |name|
      config = InstallationConfig.find_or_initialize_by(name: name)
      config.value = value
      config.save!
    end

    GlobalConfig.clear_cache
  end
end
