module Euros
  def self.to_cents(value)
    text = value.to_s.delete("€ ").strip
    text = text.include?(".") ? text.delete(",") : text.tr(",", ".")
    (BigDecimal(text) * 100).round.to_i if text.match?(/\A\d+(\.\d{1,2})?\z/)
  end
end
