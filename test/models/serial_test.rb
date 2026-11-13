require "test_helper"

class SerialTest < ActiveSupport::TestCase
  setup do
    product = Product.create!(title: "Serial product", visibility: "live", game_name: "dokkan",
                              deliverables: "serial", payment_type: "stripe")
    @variant = Variant.create!(product: product, title: "Basic", price: 1000, stock: 0)
  end

  def stored_code(serial)
    Serial.connection.select_value("SELECT code FROM serials WHERE id = #{serial.id.to_i}")
  end

  test "the code is encrypted in the database and reads back as entered" do
    serial = @variant.serials.create!(code: "  ABCD-1234 ")

    assert_equal "ABCD-1234", serial.reload.code
    assert_not_includes stored_code(serial), "ABCD-1234"
    assert_not serial.plain_code?
  end

  test "the same code added twice is stored differently each time" do
    first = @variant.serials.create!(code: "SAME")
    second = @variant.serials.create!(code: "SAME")

    assert_not_equal stored_code(first), stored_code(second)
  end

  test "a code stored before encryption is still readable and can be encrypted" do
    serial = @variant.serials.create!(code: "placeholder")
    Serial.connection.execute("UPDATE serials SET code = 'OLD-PLAIN' WHERE id = #{serial.id.to_i}")
    serial = Serial.find(serial.id)

    assert_equal "OLD-PLAIN", serial.code
    assert serial.plain_code?

    serial.encrypt

    assert_not_equal "OLD-PLAIN", stored_code(serial)
    assert_equal "OLD-PLAIN", serial.reload.code
    assert_not serial.plain_code?
  end

  test "the NOCODE test code is still recognised" do
    assert @variant.serials.create!(code: "NOCODE").reload.no_code_test?
  end
end
