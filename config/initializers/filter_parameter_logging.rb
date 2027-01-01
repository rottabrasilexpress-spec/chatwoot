# Be sure to restart your server when you modify this file.

# Configure sensitive parameters which will be filtered from the log file.
Rails.application.config.filter_parameters += [
  :password, :secret, :_key, :auth, :crypt, :salt, :certificate, :otp, :access, :private, :protected, :ssn,
  :otp_secret, :otp_code, :backup_code, :mfa_token, :otp_backup_codes
]

# Regex to filter all occurrences of 'token' in keys except for 'website_token'
filter_regex = /\A(?!.*\bwebsite_token\b).*token/i

# Apply the regex for filtering
Rails.application.config.filter_parameters += [filter_regex]

# Driver documents from the inventory pop-up (base64 files, rendered pages and
# the PDF text layer, with CPF and CNH) never go to the logs.
Rails.application.config.filter_parameters += [/\A(data|pages|text|values)\z/]

# The link and the code of an invite to the team (Rotta::Team::Invites).
Rails.application.config.filter_parameters += [/\A(invite|code)\z/]
