# Encrypts the serial codes that were stored as plain text (Serial `encrypts :code`).
# Same as `rake serials:encrypt`; safe to run again. Needs the ACTIVE_RECORD_ENCRYPTION_*
# keys (config/application.rb).
class EncryptSerialCodes < ActiveRecord::Migration[8.1]
  def up
    Serial.reset_column_information
    Serial.find_each { |serial| serial.encrypt if serial.plain_code? }
  end

  def down
    # Left encrypted: the model reads both forms (support_unencrypted_data).
  end
end
