require "test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  setup do
    @dokkan  = Game.create!(name: "dokkan",  official_name: "DBZ Dokkan Battle")
    @legends = Game.create!(name: "legends", official_name: "DRAGON BALL LEGENDS")
  end

  # ---------------------------------------------------------------
  # GET / (games index)
  # ---------------------------------------------------------------

  test "index is publicly accessible and lists games" do
    get root_url

    assert_response :ok
    assert_select ".game-card", 2
    assert_match /DBZ Dokkan Battle/, response.body
    assert_match /DRAGON BALL LEGENDS/, response.body
  end

  test "legacy /games permanently redirects to the home page" do
    get "/games"

    assert_response :moved_permanently
    assert_redirected_to root_path
  end

  test "index links each game to its products page" do
    get root_url

    assert_response :ok
    assert_select "a.game-card[href=?]", game_products_path("dokkan")
    assert_select "a.game-card[href=?]", game_products_path("legends")
  end

  test "index renders an empty state when there are no games" do
    Game.delete_all

    get root_url

    assert_response :ok
    assert_select ".empty-state"
  end

  test "index shows an uploaded game image" do
    @dokkan.image.attach(fixture_file_upload("game.png", "image/png"))

    get root_url

    assert_response :ok
    assert_select "a.game-card[href=?] img.ev-art-img[srcset*='600w'][srcset*='1200w']", game_products_path("dokkan")
  end

  # ---------------------------------------------------------------
  # Admin CRUD (new/create/edit/update/destroy)
  # ---------------------------------------------------------------

  def sign_in_as_admin
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  test "admin actions require an admin" do
    # Signed out: Devise sends you to the sign-in page.
    get new_game_url
    assert_redirected_to new_user_session_path

    assert_no_difference("Game.count") do
      post games_url, params: { game: { name: "optc", official_name: "One Piece Treasure Cruise" } }
    end
    assert_redirected_to new_user_session_path

    # Signed in without the admin flag: back to the home page.

    sign_in User.create!(email: "user@example.com", password: "password123", admin: false)
    get edit_game_url(@dokkan)
    assert_redirected_to root_path
  end

  test "admin sees the games dashboard" do
    sign_in_as_admin
    Product.create!(title: "Acc", game_name: "dokkan", visibility: "live", deliverables: "static", payment_type: "stripe")

    get dashboard_games_url

    assert_response :ok
    assert_select "td a.ar-rowlink", text: "DBZ Dokkan Battle"
    assert_select "a[href=?]", edit_game_path(@dokkan)
    # Games with products can't be deleted, so only legends gets a Delete button.
    assert_select "form[action=?]", game_path(@dokkan), count: 0
    assert_select "form[action=?]", game_path(@legends)
  end

  test "admin creates a game with an image" do
    sign_in_as_admin

    assert_difference("Game.count", 1) do
      post games_url, params: { game: { name: "OPTC", official_name: "One Piece Treasure Cruise",
                                        image: fixture_file_upload("game.png", "image/png") } }
    end
    assert_redirected_to dashboard_games_path

    game = Game.find_by!(name: "optc")
    assert game.image.attached?

    get root_url
    assert_select "a.game-card[href=?] img.ev-art-img", game_products_path("optc")
  end

  test "create re-renders the form on invalid input" do
    sign_in_as_admin

    assert_no_difference("Game.count") do
      post games_url, params: { game: { name: "has spaces", official_name: "" } }
    end
    assert_response :unprocessable_entity
    assert_select ".game-form-errors"
  end

  test "create rejects a duplicate slug and non-image uploads" do
    sign_in_as_admin

    assert_no_difference("Game.count") do
      post games_url, params: { game: { name: "dokkan", official_name: "Dupe" } }
      post games_url, params: { game: { name: "optc", official_name: "OPTC",
                                        image: fixture_file_upload("not_an_image.txt", "text/plain") } }
    end
    assert_response :unprocessable_entity
    assert_match /must be a PNG, JPEG, WebP or GIF/, response.body
  end

  test "admin edits a game and can remove its image" do
    sign_in_as_admin
    @legends.image.attach(fixture_file_upload("game.png", "image/png"))

    get edit_game_url(@legends)
    assert_response :ok
    assert_select "img.game-form-preview"

    patch game_url(@legends), params: { game: { official_name: "Dragon Ball Legends", remove_image: "1" } }

    assert_redirected_to dashboard_games_path
    @legends.reload
    assert_equal "Dragon Ball Legends", @legends.official_name
    assert_not @legends.image.attached?
  end

  test "renaming a slug moves products and discount codes with it" do
    sign_in_as_admin
    product = Product.create!(title: "Acc", game_name: "legends", visibility: "live", deliverables: "static", payment_type: "stripe")
    discount = Discount.create!(code: "LEG10", percentage: 10, amount: 5, remaining: 5, game_name: "legends")

    patch game_url(@legends), params: { game: { name: "db-legends" } }

    assert_redirected_to dashboard_games_path
    assert_equal "db-legends", product.reload.game_name
    assert_equal "db-legends", discount.reload.game_name
  end

  test "admin deletes a game without products" do
    sign_in_as_admin

    assert_difference("Game.count", -1) { delete game_url(@legends) }
    assert_redirected_to dashboard_games_path
  end

  test "a game with products can't be deleted" do
    sign_in_as_admin
    Product.create!(title: "Acc", game_name: "dokkan", visibility: "live", deliverables: "static", payment_type: "stripe")

    assert_no_difference("Game.count") { delete game_url(@dokkan) }
    assert_redirected_to dashboard_games_path
    assert_match /still has 1 product/, flash[:alert]
  end
  test "admin can open the new game form" do
    sign_in_as_admin

    get new_game_url

    assert_response :ok
    assert_select "form[action=?]", games_path
  end

  test "update re-renders the form on invalid input" do
    sign_in_as_admin

    patch game_url(@dokkan), params: { game: { name: "Not A Slug!", official_name: "" } }

    assert_response :unprocessable_entity
    assert_equal "dokkan", @dokkan.reload.name
  end
end
