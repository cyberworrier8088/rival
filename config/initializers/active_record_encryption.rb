# Active Record encryption, for secrets we keep (like Hackatime access tokens).
# Keys come from the environment when set, otherwise they're derived from
# secret_key_base, so every environment has them without extra setup.
derived = ->(name) { Rails.application.key_generator.generate_key("active_record_encryption/#{name}", 32).unpack1("H*") }

Rails.application.config.active_record.encryption.tap do |config|
  config.primary_key = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY") { derived.("primary_key") }
  config.deterministic_key = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY") { derived.("deterministic_key") }
  config.key_derivation_salt = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT") { derived.("key_derivation_salt") }
end
