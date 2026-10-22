class ProductsController < ApplicationController
    before_action :authenticate_admin!, except: [:index, :show]
    before_action :set_game, only: [:index, :show]

    def index
        @all_products = Product.visible.includes(:variants, :tags, product_images: { image_attachment: :blob })
            .where(game_name: params[:game])
            .order(priority: :asc)
            .to_a

        # Tier filter chips (All / Epic / Rare / Common); unknown values show all.
        @tier = params[:tier].presence_in(Product::TIERS)
        @tier_counts = @all_products.map(&:tier).tally
        @products = @tier ? @all_products.select { |product| product.tier == @tier } : @all_products

        ahoy.track "Viewed products", game: @game&.name
    end

    def show
        @product = Product.includes(:variants, :tags,
                localized_descriptions: :language,
                product_images: { image_attachment: :blob })
            .find(params[:id])

        unless @product.visibility == "live"
            redirect_to products_path
        end

        @images = @product.product_images.to_a
        @descriptions = @product.localized_descriptions
        @text = "## Contact (if no email received)
- Instagram / Discord: @dokkanarnis
- Email: dokkanriftmanagement@tuta.com"

        ahoy.track "Viewed product", product: @product.id, title: @product.title, game: @product.game_name
    end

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
        @languages = Language.all
        @sold_count = sold_count(@product)
    end

    def update
        #raise params.inspect
        @product = Product.find(params[:id])
        @languages = Language.all
        @product.assign_attributes(product_params)


        if @product.save
            flash[:successful_edit] = "Saved successfully."
            redirect_to dashboard_products_path
        else
            flash.now[:fail_edit] = "Failed to save: #{@product.errors.full_messages.to_sentence}."
            @sold_count = sold_count(@product)
            render :edit, status: :unprocessable_entity
        end
    end

    def product_visibility
        @product = Product.find(params[:id])
        new_visibility = @product.visibility == "live" ? "hidden" : "live"
        @product.update!(visibility: new_visibility)
        redirect_to dashboard_products_path
    end

    def update_priorities
        flash[:notice] = "Product order updated."
        updated = 0

        params.fetch(:priorities, {}).each do |product_id, priority|
            next if priority.blank?

            product = Product.find_by(id: product_id)
            next if product.nil? || priority.to_i == product.priority

            product.update(priority: priority)
            updated += 1
        end

        flash[:notice] = "No order changes to save." if updated.zero?
        # Reorder mode posts the game it was showing; go back to the normal list for it.
        if params.key?(:game_name)
            redirect_to dashboard_products_path(game_name: params[:game_name].to_s)
        else
            redirect_back fallback_location: dashboard_products_path
        end
    end


    def duplicate_product
        @original_p = Product.includes(:variants, :localized_descriptions, :product_tags).find(params[:id])
        @original_v = @original_p.variants
        @original_d = @original_p.localized_descriptions

        @product = Product.create!(@original_p.attributes.except("id","created_at","updated_at"))
        @product.update!(title: @product.title + " Copy", tag_ids: @original_p.product_tags.map(&:tag_id))

        # Serial codes are unique, so they aren't copied; a serial copy starts with no stock.
        @original_v.each do |variant|
            attributes = variant.attributes.except("id", "created_at","updated_at")
            attributes["stock"] = 0 if @product.serial?
            v = Variant.create!(attributes)
            v.update!(product_id: @product.id)
        end

        @original_d.each do |description|
            d = LocalizedDescription.create!(
                description: description.description, 
                language_id: description.language_id,
                product_id: @product.id)
        end

        redirect_to edit_product_path(@product)
    end

    def destroy
        @product = Product.find(params[:id])
        title = @product.title
        @product.destroy!
        flash[:notice] = "\"#{title}\" deleted — existing orders preserved."
        redirect_to dashboard_products_path
    end

    # ---- Alternative product view designs ----

    def show_hero
        render :show_hero
    end

    def show_minimal
        render :show_minimal
    end

    def show_split
        render :show_split
    end

    def show_card
        render :show_card
    end

    def show_gallery
        render :show_gallery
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

    # Units sold of this product across completed orders (editor side column).
    def sold_count(product)
        OrderItem.joins(:order)
            .where(product_id: product.id, orders: { status: Order::PURCHASED_STATUSES })
            .sum(:quantity)
    end

    def set_game
        @game = Game.find_by!(name: params[:game]) if params[:game].present?
    end

    def set_product_for_designs
        @product = Product.includes(:variants, product_images: :image_attachment).find(params[:id])
        redirect_to products_path unless @product.visibility == "live"
    end

end
