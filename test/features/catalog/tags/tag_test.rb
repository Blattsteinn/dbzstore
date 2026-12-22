require "test_helper"

class TagTest < ActiveSupport::TestCase
  setup do
    @dokkan  = Game.create!(name: "dokkan", official_name: "Dokkan Battle")
    @legends = Game.create!(name: "legends", official_name: "Legends")
  end

  test "requires a name" do
    assert_not Tag.new(game: @dokkan, name: "").valid?
  end

  test "names are unique per game, case-insensitively" do
    Tag.create!(game: @dokkan, name: "10 LRs")

    assert_not Tag.new(game: @dokkan, name: "10 lrs").valid?
    assert Tag.new(game: @legends, name: "10 LRs").valid?
  end

  test "products can be tagged and deleting a tag detaches it" do
    product = Product.create!(title: "Tagged account", game_name: "dokkan")
    tag = Tag.create!(game: @dokkan, name: "14,000 stones")
    product.update!(tag_ids: [tag.id])

    assert_equal [tag], product.reload.tags
    assert_difference("ProductTag.count", -1) { tag.destroy }
    assert_empty product.reload.tags
  end

  test "changing a product's game drops tags from the old game" do
    product = Product.create!(title: "Tagged account", game_name: "dokkan")
    product.update!(tag_ids: [Tag.create!(game: @dokkan, name: "10 LRs").id])

    product.update!(game_name: "legends")

    assert_empty product.reload.tags
  end
end
