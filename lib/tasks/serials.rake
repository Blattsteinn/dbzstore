namespace :serials do
  desc "Encrypt serial codes still stored as plain text (safe to run again)"
  task encrypt: :environment do
    count = 0
    Serial.find_each do |serial|
      next unless serial.plain_code?

      serial.encrypt
      count += 1
    end
    puts "Encrypted #{count} serial code(s)."
  end

  desc "Count serial codes stored encrypted / as plain text"
  task encryption_status: :environment do
    plain = Serial.find_each.count(&:plain_code?)
    puts "#{Serial.count - plain} encrypted, #{plain} plain."
  end
end
