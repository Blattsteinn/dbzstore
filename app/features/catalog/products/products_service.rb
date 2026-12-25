class ProductsService
    def self.duplicate(product)
        copy = product.dup
        copy.title = "#{product.title} Copy"
        copy.featured = false
        copy.sale_percentage = 0
        copy.sale_ends_on = nil
        copy.tag_ids = product.tag_ids
        product.variants.each do |variant|
            copy.variants.build(variant.attributes.except("id", "product_id", "created_at", "updated_at"))
        end
        product.localized_descriptions.each do |description|
            copy.localized_descriptions.build(description: description.description, language_id: description.language_id)
        end
        copy.save!
        copy
    end

    def self.reorder(priorities, featured_ids: nil)
        priorities = priorities.to_h.compact_blank.transform_keys(&:to_s).transform_values(&:to_i)
        products = Product.where(id: priorities.keys).to_a
        products.each do |product|
            product.priority = priorities[product.id.to_s]
            product.featured = featured_ids.include?(product.id.to_s) if featured_ids
        end
        changed = products.select(&:changed?)

        Product.transaction { changed.each(&:save!) }
        changed.size
    end
end
