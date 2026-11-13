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

  test "a serial product's stock is the number of serials; repeated codes count, blank lines don't" do
    product = build_product(deliverables: "serial",
                            variants_attributes: [{ title: "V", price: 100, stock: 9, new_serial_codes: "AAA\n BBB \n\nAAA\n" }])
    product.save!

    variant = product.variants.first.reload
    assert_equal %w[AAA BBB AAA], variant.serials.pluck(:code)
    assert_equal 3, variant.stock
  end

  test "removing and adding serials updates stock" do
    product = build_product(deliverables: "serial", variants_attributes: [{ title: "V", new_serial_codes: "AAA\nBBB" }])
    product.save!
    variant = product.variants.first
    removed = variant.serials.find_by!(code: "AAA")

    product.update!(variants_attributes: [{ id: variant.id, new_serial_codes: "CCC\nDDD\nBBB",
                                            serials_attributes: [{ id: removed.id, _destroy: "1" }] }])

    variant.reload
    # BBB was pasted again: repeated codes are kept, each line is one unit.
    assert_equal %w[BBB CCC DDD BBB], variant.serials.pluck(:code)
    assert_equal 4, variant.stock
  end

  test "a static product keeps its manual stock" do
    product = build_product(deliverables: "static", variants_attributes: [{ title: "V", stock: 7 }])
    product.save!

    assert_equal 7, product.variants.first.reload.stock
  end

  test "stock counts only available serials and a sold code can be added again" do
    product = build_product(deliverables: "serial", variants_attributes: [{ title: "V", new_serial_codes: "AAA\nBBB" }])
    product.save!
    variant = product.variants.first
    variant.serials.find_by!(code: "AAA").update!(available: false)

    # Loaded fresh, as the editor does (the objects above still hold the unsold AAA).
    product = Product.find(product.id)
    product.update!(variants_attributes: [{ id: variant.id, new_serial_codes: "AAA\nCCC" }])

    variant.reload
    assert_equal %w[AAA BBB AAA CCC], variant.serials.pluck(:code)
    assert_equal 3, variant.stock
  end

  test "variants are ordered by id" do
    product = build_product(deliverables: "static", variants_attributes: [{ title: "First" }, { title: "Second" }])
    product.save!
    product.variants.first.update!(title: "First (edited)")

    assert_equal ["First (edited)", "Second"], product.reload.variants.map(&:title)
  end

  test "duplicate! copies variants, descriptions and tags under a new title" do
    game = Game.find_or_create_by!(name: "dokkan") { |g| g.official_name = "DBZ Dokkan Battle" }
    tag = Tag.create!(game: game, name: "10 LRs")
    language = Language.create!(name: "en", full_name: "English")
    product = build_product(deliverables: "static", variants_attributes: [{ title: "V", price: 999, stock: 4 }])
    product.localized_descriptions.build(language: language, description: "Great account")
    product.tag_ids = [tag.id]
    product.save!

    copy = product.duplicate!

    assert_not_equal product.id, copy.id
    assert_equal "Acc Copy", copy.title
    assert_equal [["V", 999, 4]], copy.variants.map { |v| [v.title, v.price, v.stock] }
    assert_equal ["Great account"], copy.localized_descriptions.map(&:description)
    assert_equal [tag.id], copy.reload.tag_ids
    assert_equal 1, product.reload.variants.count
  end

  test "duplicate! leaves serials behind, so a serial copy starts at stock 0" do
    product = build_product(deliverables: "serial", variants_attributes: [{ title: "V", new_serial_codes: "AAA\nBBB" }])
    product.save!

    copy = product.duplicate!

    assert_equal [0], copy.variants.map(&:stock)
    assert_empty copy.variants.first.serials
  end

  test "reorder! updates only changed priorities and ignores blanks" do
    a = build_product(deliverables: "static").tap { |p| p.priority = 1; p.save! }
    b = build_product(deliverables: "static").tap { |p| p.priority = 2; p.save! }

    assert_equal 1, Product.reorder!(a.id.to_s => "1", b.id.to_s => "5", "0" => "3", "999999" => "")

    assert_equal [1, 5], [a.reload.priority, b.reload.priority]
  end

  test "units_sold counts paid orders only" do
    product = build_product(deliverables: "static", variants_attributes: [{ title: "Basic", price: 1000, stock: 9 }])
    product.save!
    other = build_product(deliverables: "static", variants_attributes: [{ title: "Basic", price: 1000, stock: 9 }])
    other.save!

    sell = ->(item_product, status) do
      order = Order.create!(email: "buyer@example.com", status: status)
      order.order_items.create!(product: item_product, variant: item_product.variants.first, quantity: 1, price: 1000)
    end
    sell.call(product, "paid")
    sell.call(product, "paid")
    sell.call(product, "pending")
    sell.call(product, "refunded")
    sell.call(other, "paid")

    assert_equal 2, product.units_sold
    assert_equal 1, other.units_sold
    assert_equal 0, build_product(deliverables: "static").tap(&:save!).units_sold
  end

  test "visible, for_game and by_priority pick the storefront's products in order" do
    second = build_product(deliverables: "static").tap { |p| p.update!(visibility: "live", priority: 2) }
    first = build_product(deliverables: "static").tap { |p| p.update!(visibility: "live", priority: 1) }
    hidden = build_product(deliverables: "static").tap { |p| p.update!(priority: 0) }
    elsewhere = build_product(deliverables: "static").tap { |p| p.update!(visibility: "live", game_name: "legends") }

    assert_equal [first, second], Product.visible.for_game("dokkan").by_priority.to_a
    assert first.live?
    assert_not hidden.live?
    assert_equal [elsewhere], Product.visible.for_game("legends").to_a
  end
  test "a product without images has no primary image, thumbnail or display image" do
    product = build_product(deliverables: "static")
    product.save!

    assert_nil product.primary_image
    assert_nil product.thumbnail
    assert_nil product.display_image
  end

  test "a serial variant being removed is left alone while stock is synced" do
    product = build_product(deliverables: "serial", variants_attributes: [
      { title: "Keep", new_serial_codes: "AAA" }, { title: "Drop", new_serial_codes: "BBB\nCCC" }
    ])
    product.save!
    keep, drop = Product.find(product.id).variants.to_a

    Product.find(product.id).update!(variants_attributes: [{ id: drop.id, _destroy: "1" }])

    assert_equal [keep.id], product.reload.variants.pluck(:id)
    assert_equal 1, keep.reload.stock
    assert_equal 0, Serial.where(variant_id: drop.id).count
  end
end
