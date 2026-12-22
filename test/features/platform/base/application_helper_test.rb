require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  setup do
    @game = Game.create!(name: "optc", official_name: "One Piece Treasure Cruise")
  end

  test "a game without art has no image path and no image tag" do
    assert_nil game_image_path(@game)
    assert_nil game_image_tag(@game, sizes: "100vw")
  end

  test "an uploaded game image gets a 600w/1200w srcset" do
    @game.image.attach(io: File.open(file_fixture("game.png")), filename: "game.png", content_type: "image/png")

    html = game_image_tag(@game, sizes: "50vw", alt: "One Piece")

    assert_includes html, 'sizes="50vw"'
    assert_includes html, 'alt="One Piece"'
    assert_match(/srcset="\S+ 600w, \S+ 1200w"/, html)
  end

  test "a game with only a legacy bundled image gets a plain image tag" do
    stub :game_image_path, "/assets/optc.jpg" do
      html = game_image_tag(@game, sizes: "50vw", alt: "One Piece")

      assert_includes html, 'src="/assets/optc.jpg"'
      assert_not_includes html, "srcset"
    end
  end

  test "navigation_games lists the games" do
    assert_includes navigation_games.map(&:name), "optc"
  end
end
