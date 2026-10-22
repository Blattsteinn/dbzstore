require "test_helper"

class ProductTest < ActiveSupport::TestCase
  def build_product(deliverables:, variants_attributes: [])
    Product.new(title: "Acc", game_name: "dokkan", visibility: "hidden", payment_type: "single_payment",
                deliverables: deliverables, variants_attributes: variants_attributes)
  end

  test "deliverables must be static or serial" do
    assert build_product(deliverables: "static").valid?
    assert build_product(deliverables: "serial").valid?
    assert_not build_product(deliverables: "licence").valid?
  end

  test "a serial product's stock is the number of serials, ignoring duplicates and blank lines" do
    product = build_product(deliverables: "serial",
                            variants_attributes: [{ title: "V", price: 100, stock: 9, new_serial_codes: "AAA\n BBB \n\nAAA\n" }])
    product.save!

    variant = product.variants.first.reload
    assert_equal %w[AAA BBB], variant.serials.pluck(:code)
    assert_equal 2, variant.stock
  end

  test "removing and adding serials updates stock" do
    product = build_product(deliverables: "serial", variants_attributes: [{ title: "V", new_serial_codes: "AAA\nBBB" }])
    product.save!
    variant = product.variants.first
    removed = variant.serials.find_by!(code: "AAA")

    product.update!(variants_attributes: [{ id: variant.id, new_serial_codes: "CCC\nDDD\nBBB",
                                            serials_attributes: [{ id: removed.id, _destroy: "1" }] }])

    variant.reload
    assert_equal %w[BBB CCC DDD], variant.serials.pluck(:code)
    assert_equal 3, variant.stock
  end

  test "a static product keeps its manual stock" do
    product = build_product(deliverables: "static", variants_attributes: [{ title: "V", stock: 7 }])
    product.save!

    assert_equal 7, product.variants.first.reload.stock
  end
end
