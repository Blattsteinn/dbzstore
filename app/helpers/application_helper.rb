module ApplicationHelper
  # Games for the nav dropdown (memoized per request).
  def navigation_games
    @navigation_games ||= Game.order(:name).all
  end

  # Game art: the image uploaded from the dashboard (webp :tile variant), else
  # the legacy app/assets/images/<game.name>.jpg. Returns nil when a game has
  # neither, so views can fall back to the grid placeholder.
  def game_image_path(game, variant = :tile)
    return url_for(game.image.variant(variant)) if game.image.attached?

    logical_path = "#{game.name}.jpg"
    asset_path(logical_path) if Rails.application.assets.load_path.find(logical_path)
  end

  # <img> for game art; uploads get a 600w/1200w srcset so browsers pick the
  # smaller copy for small tiles. Nil when the game has no art at all.
  def game_image_tag(game, sizes:, **options)
    if game.image.attached?
      image_tag game_image_path(game), sizes: sizes, **options,
        srcset: "#{game_image_path(game, :thumb)} 600w, #{game_image_path(game, :tile)} 1200w"
    elsif (path = game_image_path(game))
      image_tag path, **options
    end
  end

  # Active-state helper for nav links. Pass controller name(s) and optional
  # action name(s); with no actions, any action in the controller matches.
  def nav_active?(controllers, actions = [])
    controllers = Array(controllers).map(&:to_s)
    actions = Array(actions).map(&:to_s)
    controllers.include?(controller_name) && (actions.empty? || actions.include?(action_name))
  end
end
