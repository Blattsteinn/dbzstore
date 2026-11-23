require "application_system_test_case"

# Game editor › Hero roster: choosing art and cropping it in the 3:4 frame
# (art_crop_controller.js).
class AdminRosterArtTest < ApplicationSystemTestCase
  setup do
    @game = Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    @product = Product.create!(title: "Whale Account", game_name: "dokkan", visibility: "live",
                               deliverables: "static", payment_type: "single_payment")
    sign_in_admin
  end

  def crop_values(index = 0)
    %w[x y w h].map { |field| find("input[name='game[roster_slots_attributes][#{index}][crop_#{field}]']", visible: :all).value.to_f }
  end

  test "picking art fills the frame with a centred crop; zoom and drag change it; it is saved" do
    visit edit_game_path(@game)
    slot = find_all(".ar-roster-slot").first

    within(slot) do
      assert_selector "[data-art-crop-target=empty]", text: "No art yet"
      assert find("input[type=range]")[:disabled]
      attach_file "game[roster_slots_attributes][0][art]", file_fixture("game.png")
      assert_selector ".ar-crop img:not([hidden])"
      assert_no_selector "[data-art-crop-target=empty]"
      select "Whale Account", from: "game[roster_slots_attributes][0][product_id]"
    end

    # game.png is 16×9 landscape: the 3:4 frame covers its full height, centred.
    x, y, w, h = crop_values
    assert_in_delta 1.0, h, 0.01
    assert_in_delta 0.42, w, 0.01 # (3/4 ÷ 16/9) of the width
    assert_in_delta (1 - w) / 2, x, 0.01
    assert_in_delta 0.0, y, 0.01

    # Zooming in shrinks the crop around the centre.
    find_all(".ar-roster-slot input[type=range]").first.set(2)
    _, _, zoomed_w, zoomed_h = crop_values
    assert_in_delta w / 2, zoomed_w, 0.01
    assert_in_delta 0.5, zoomed_h, 0.01

    # The arrow keys pan: ← shows more of the left side (the crop moves left).
    before_x = crop_values.first
    find_all(".ar-crop").first.send_keys(:arrow_left)
    assert_operator crop_values.first, :<, before_x

    click_button "Save changes"
    assert_current_path dashboard_games_path

    slot = @game.roster_slots.sole
    assert slot.art.attached?
    assert_equal @product, slot.product
    assert slot.cropped?
    assert_in_delta 0.5, slot.crop_h, 0.01

    # Re-opening the editor restores the same crop in the frame.
    visit edit_game_path(@game)
    assert_selector ".ar-crop img[src]:not([hidden])"
    assert_in_delta 2.0, find_all(".ar-roster-slot input[type=range]").first.value.to_f, 0.05
  end
end
