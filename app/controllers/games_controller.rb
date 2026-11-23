class GamesController < ApplicationController
    before_action :authenticate_admin!, except: [:index]
    before_action :set_game, only: [:edit, :update, :destroy]

    def index
        @games = Game.with_attached_image.order(:created_at)
        # Live accounts per game, for the roster slots and game tiles.
        @product_counts = Product.visible.group(:game_name).count
    end

    def new
        @game = Game.new
    end

    def create
        @game = Game.new(game_params)
        if @game.save
            redirect_to dashboard_games_path, notice: "Game \"#{@game.official_name}\" created."
        else
            render :new, status: :unprocessable_entity
        end
    end

    def edit
    end

    def update
        if @game.update(game_params)
            # "Remove image" only applies when no replacement was uploaded.
            @game.image.purge_later if params.dig(:game, :remove_image) == "1" && params.dig(:game, :image).blank?
            redirect_to dashboard_games_path, notice: "Game \"#{@game.official_name}\" updated."
        else
            render :edit, status: :unprocessable_entity
        end
    end

    def destroy
        if @game.destroy
            redirect_to dashboard_games_path, notice: "Game \"#{@game.official_name}\" deleted."
        else
            redirect_to dashboard_games_path, alert: @game.errors.full_messages.to_sentence
        end
    end

    private

    def set_game
        @game = Game.find(params[:id])
    end

    def game_params
        params.expect(game: [:name, :official_name, :image,
            roster_slots_attributes: [[:id, :position, :product_id, :art, :remove_art, :crop_x, :crop_y, :crop_w, :crop_h]]])
    end
end
