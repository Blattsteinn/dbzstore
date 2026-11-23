class ProductsController < ApplicationController
    before_action :authenticate_admin!, except: [:index, :show]
    before_action :set_game, only: [:index, :show]
    before_action :set_product, only: [:update, :duplicate, :destroy]
    
    # --- Public ---

    def index
        @all_products = Product.visible.for_game(@game.name).by_priority
            .includes(:variants, :tags, product_images: { image_attachment: :blob })
            .to_a

        @tier = params[:tier].presence_in(Product::TIERS)
        @tier_counts = @all_products.map(&:tier).tally
        @products = @tier ? @all_products.select { |product| product.tier == @tier } : @all_products

        # Hero roster set up in the game editor, as [slot, product] pairs: a slot linking
        # an account shows while that account is live here; a slot with art and no
        # account is a plain picture ([slot, nil]).
        live_by_id = @all_products.index_by(&:id)
        @roster = @game.roster_slots.with_attached_art.filter_map do |slot|
            if slot.product_id
                product = live_by_id[slot.product_id]
                [slot, product] if product
            elsif slot.art.attached?
                [slot, nil]
            end
        end

        @festival = Festival.active_for(@game.name)

        ahoy.track "Viewed products", game: @game.name
    end

    def show
        # Hidden products and products of another game are a 404.
        @product = Product.visible.for_game(@game.name)
            .includes(:variants, :tags, localized_descriptions: :language, product_images: { image_attachment: :blob })
            .find(params[:id])

        @images = @product.product_images.to_a
        @descriptions = @product.localized_descriptions

        ahoy.track "Viewed product", product: @product.id, title: @product.title, game: @product.game_name
    end

    # --- Admin ---

    def new
        @product = Product.new
        @product.product_images.build
        @product.variants.build
    end

    def create
        @product = Product.new(product_params)
        if @product.save
            # Straight into the editor: variants, codes, tags and images are added there.
            redirect_to edit_product_path(@product), notice: "Product created. Add variants and images, then save."
        else
            render :new, status: :unprocessable_entity
        end
    end

    def edit
        @product = Product.includes(:product_tags, variants: :serials, product_images: :image_attachment).find(params[:id])
        load_editor_data
    end

    def update
        if @product.update(product_params)
            flash[:successful_edit] = "Saved successfully."
            redirect_to dashboard_products_path
        else
            flash.now[:fail_edit] = "Failed to save: #{@product.errors.full_messages.to_sentence}."
            load_editor_data
            render :edit, status: :unprocessable_entity
        end
    end

    def update_priorities
        updated = Product.reorder!(params.fetch(:priorities, {}).to_unsafe_h)
        flash[:notice] = updated.zero? ? "No order changes to save." : "Product order updated."

        # Reorder mode posts the game it was showing; go back to the normal list for it.
        if params.key?(:game_name)
            redirect_to dashboard_products_path(game_name: params[:game_name].to_s)
        else
            redirect_back fallback_location: dashboard_products_path
        end
    end

    def duplicate
        redirect_to edit_product_path(@product.duplicate!)
    end

    def destroy
        title = @product.title
        @product.destroy!
        flash[:notice] = "\"#{title}\" deleted — existing orders preserved."
        redirect_to dashboard_products_path
    end

    private
    def product_params
        # Nested attributes include :id, because they are used only within product#edit/update
        # Destroy is an optimal parameter that marks for destruction.
        params.expect(product: [:title, :visibility, :payment_type, :deliverables, :game_name, :priority, :tier,
        product_images_attributes: [[:image, :priority, :_destroy, :id]],
        localized_descriptions_attributes: [[:language_id, :description, :_destroy, :id]],
        variants_attributes: [[:stock, :price, :price_euros, :title, :description, :_destroy, :id, :new_serial_codes,
            serials_attributes: [[:code, :_destroy, :id]]]],
        tag_ids: []
        ])
    end

    def set_game
        @game = Game.find_by!(name: params[:game])
    end

    def set_product
        @product = Product.find(params[:id])
    end

    # Editor side data: description languages and units sold.
    def load_editor_data
        @languages = Language.all
        @sold_count = @product.units_sold
    end
end
