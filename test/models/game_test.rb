require "test_helper"

class GameTest < ActiveSupport::TestCase
  def build_game(**attrs)
    Game.new({ name: "legends", official_name: "Dragon Ball Legends" }.merge(attrs))
  end

  def product_for(game_name)
    Product.create!(title: "Acc", game_name: game_name, visibility: "live",
                    deliverables: "static", payment_type: "single_payment")
  end

  test "the slug is stripped and lowercased" do
    game = build_game(name: "  One-Piece ")

    assert game.valid?
    assert_equal "one-piece", game.name
  end

  test "the slug only takes lowercase letters, digits and single dashes" do
    %w[dokkan one-piece-2 7ds].each do |slug|
      assert build_game(name: slug).valid?, "#{slug.inspect} should be valid"
    end

    ["", "my game", "dokkan_battle", "-dokkan", "dokkan-", "one--piece", "dokkan/x", "dökkan"].each do |slug|
      assert_not build_game(name: slug).valid?, "#{slug.inspect} should be invalid"
    end
  end

  test "the slug is unique, whatever the case" do
    build_game.save!

    duplicate = build_game(name: "LEGENDS")

    assert_not duplicate.valid?
    assert duplicate.errors[:name].any?
  end

  test "the official name is required" do
    game = build_game(official_name: " ")

    assert_not game.valid?
    assert game.errors[:official_name].any?
  end

  test "products are found by the slug" do
    game = build_game.tap(&:save!)
    mine = product_for("legends")
    product_for("dokkan")

    assert_equal [mine], game.products.to_a
  end

  test "renaming the slug moves products and discount codes with it" do
    game = build_game.tap(&:save!)
    product = product_for("legends")
    other = product_for("dokkan")
    discount = Discount.create!(code: "LEG10", amount: 1, percentage: 10, remaining: 1, game_name: "legends")

    game.update!(name: "db-legends")

    assert_equal "db-legends", product.reload.game_name
    assert_equal "db-legends", discount.reload.game_name
    assert_equal "dokkan", other.reload.game_name
  end

  test "changing only the official name leaves products alone" do
    game = build_game.tap(&:save!)
    product = product_for("legends")

    assert_no_changes -> { product.reload.updated_at } do
      game.update!(official_name: "DB Legends")
    end
  end

  test "a game with products can't be deleted and keeps its tags" do
    game = build_game.tap(&:save!)
    game.tags.create!(name: "10 LRs")
    product_for("legends")

    assert_not game.destroy
    assert_includes game.errors[:base].first, "1 product"
    assert Game.exists?(game.id)
    assert_equal 1, game.tags.count
  end

  test "deleting a game without products deletes its tags" do
    game = build_game.tap(&:save!)
    tag = game.tags.create!(name: "10 LRs")

    assert game.destroy
    assert_not Tag.exists?(tag.id)
  end

  test "the image must be a PNG, JPEG, WebP or GIF" do
    game = build_game
    game.image.attach(io: file_fixture("game.png").open, filename: "game.png", content_type: "image/png")
    assert game.valid?

    game = build_game
    game.image.attach(io: file_fixture("not_an_image.txt").open, filename: "cover.txt", content_type: "text/plain")
    assert_not game.valid?
    assert_includes game.errors[:image], "must be a PNG, JPEG, WebP or GIF"
  end
end
