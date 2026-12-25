require "test_helper"

class ProductsServiceTest < ActiveSupport::TestCase
  def build_product(deliverables:, variants_attributes: [])
    Product.new(title: "Acc", game_name: "dokkan", visibility: "hidden", payment_type: "single_payment",
                deliverables: deliverables, variants_attributes: variants_attributes)
  end

  test "duplicate copies variants, descriptions and tags under a new title" do
    game = Game.find_or_create_by!(name: "dokkan") { |g| g.official_name = "DBZ Dokkan Battle" }
    tag = Tag.create!(game: game, name: "10 LRs")
    language = Language.create!(name: "en", full_name: "English")
    product = build_product(deliverables: "static", variants_attributes: [{ title: "V", price: 999, stock: 4 }])
    product.localized_descriptions.build(language: language, description: "Great account")
    product.tag_ids = [tag.id]
    product.save!

    copy = ProductsService.duplicate(product)

    assert_not_equal product.id, copy.id
    assert_equal "Acc Copy", copy.title
    assert_equal [["V", 999, 4]], copy.variants.map { |v| [v.title, v.price, v.stock] }
    assert_equal ["Great account"], copy.localized_descriptions.map(&:description)
    assert_equal [tag.id], copy.reload.tag_ids
    assert_equal 1, product.reload.variants.count
  end

  test "duplicate leaves serials behind, so a serial copy starts at stock 0" do
    product = build_product(deliverables: "serial", variants_attributes: [{ title: "V", new_serial_codes: "AAA\nBBB" }])
    product.save!

    copy = ProductsService.duplicate(product)

    assert_equal [0], copy.variants.map(&:stock)
    assert_empty copy.variants.first.serials
  end

  test "duplicate does not feature the copy" do
    product = build_product(deliverables: "static").tap { |p| p.featured = true; p.save! }

    assert_not_predicate ProductsService.duplicate(product), :featured?
  end

  test "reorder sets featured only when it is given the ids" do
    a = build_product(deliverables: "static").tap { |p| p.featured = true; p.save! }
    b = build_product(deliverables: "static").tap(&:save!)
    priorities = { a.id => a.priority, b.id => b.priority }

    assert_equal 0, ProductsService.reorder(priorities)
    assert_equal 2, ProductsService.reorder(priorities, featured_ids: [b.id.to_s])

    assert_equal [false, true], [a.reload.featured, b.reload.featured]
  end

  test "reorder updates only changed priorities and ignores blanks" do
    a = build_product(deliverables: "static").tap { |p| p.priority = 1; p.save! }
    b = build_product(deliverables: "static").tap { |p| p.priority = 2; p.save! }

    assert_equal 1, ProductsService.reorder({ a.id.to_s => "1", b.id.to_s => "5", "0" => "3", "999999" => "" })

    assert_equal [1, 5], [a.reload.priority, b.reload.priority]
  end

  test "duplicate does not carry the sale over" do
    product = build_product(deliverables: "static").tap { |p| p.sale_percentage = 30; p.sale_ends_on = Date.tomorrow; p.save! }

    copy = ProductsService.duplicate(product)

    assert_equal [0, nil], [copy.sale_percentage, copy.sale_ends_on]
    assert_equal 30, product.reload.sale_percentage
  end
end
