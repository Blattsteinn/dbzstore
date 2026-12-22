require "test_helper"

class RosterSlotTest < ActiveSupport::TestCase
  include ActionDispatch::TestProcess::FixtureFile
  include ActiveJob::TestHelper

  setup do
    @game = Game.create!(name: "dokkan", official_name: "DBZ Dokkan Battle")
    Game.create!(name: "legends", official_name: "Dragon Ball Legends")
    @product = Product.create!(title: "Whale", game_name: "dokkan", visibility: "live",
                               deliverables: "static", payment_type: "stripe")
  end

  def art(name = "game.png", type = "image/png")
    fixture_file_upload(name, type)
  end

  test "a slot has a position 1–3, unique per game" do
    assert RosterSlot.create!(game: @game, position: 1, product: @product)
    assert_not RosterSlot.new(game: @game, position: 1).valid?
    assert_not RosterSlot.new(game: @game, position: 4).valid?
    assert RosterSlot.new(game: Game.find_by!(name: "legends"), position: 1).valid?
  end

  test "the product must belong to the slot's game" do
    other = Product.create!(title: "Other", game_name: "legends", visibility: "live",
                            deliverables: "static", payment_type: "stripe")
    slot = RosterSlot.new(game: @game, position: 1, product: other)

    assert_not slot.valid?
    assert_includes slot.errors[:product].first, "DBZ Dokkan Battle"
  end

  test "art must be an image, and remove_art purges it" do
    slot = RosterSlot.new(game: @game, position: 1, art: art("not_an_image.txt", "text/plain"))
    assert_not slot.valid?
    assert_includes slot.errors[:art], "must be a PNG, JPEG, WebP or GIF"

    slot = RosterSlot.create!(game: @game, position: 1, art: art)
    assert slot.art.attached?

    perform_enqueued_jobs { slot.update!(remove_art: true) }
    assert_not slot.reload.art.attached?
  end

  test "portrait cuts the chosen crop out of the original, in pixels" do
    slot = RosterSlot.create!(game: @game, position: 1, art: art) # game.png is 16×9
    assert_not slot.cropped?
    assert_equal slot.art.variant(:portrait).variation.key, slot.portrait.variation.key

    slot.update!(crop_x: 0.25, crop_y: 0.1, crop_w: 0.5, crop_h: 0.6)
    transformations = slot.reload.portrait.variation.transformations

    assert_equal [4, 1, 8, 5], transformations[:crop]
    assert_equal [600, 800], transformations[:resize_to_limit]
  end

  test "a crop must be complete and inside the image" do
    slot = RosterSlot.new(game: @game, position: 1, crop_x: 0.1)
    assert_not slot.valid?
    assert_includes slot.errors[:base].first, "incomplete"

    slot.assign_attributes(crop_y: 0, crop_w: 0.95, crop_h: 1)
    assert_not slot.valid?
    assert_includes slot.errors[:base], "Crop must be inside the image"

    slot.crop_w = 0.9
    assert slot.valid?
  end

  test "deleting the product empties the slot; deleting the game removes its slots" do
    slot = RosterSlot.create!(game: @game, position: 1, product: @product)

    @product.destroy!
    assert_nil slot.reload.product

    @game.destroy!
    assert_not RosterSlot.exists?(slot.id)
  end

  test "the editor always gets three slots, saved ones first in place" do
    RosterSlot.create!(game: @game, position: 2, product: @product)

    slots = @game.reload.roster_slots_for_form

    assert_equal [1, 2, 3], slots.map(&:position)
    assert_equal [false, true, false], slots.map(&:persisted?)
  end
end
