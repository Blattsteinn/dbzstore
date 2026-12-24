class ProductsService
    def self.duplicate(product)
        copy = product.dup
        copy.title = "#{product.title} Copy"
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

    def self.reorder(priorities)
        priorities = priorities.to_h.compact_blank.transform_keys(&:to_s).transform_values(&:to_i)
        changed = Product.where(id: priorities.keys).reject { |product| product.priority == priorities[product.id.to_s] }

        Product.transaction do
            changed.each { |product| product.update!(priority: priorities[product.id.to_s]) }
        end
        changed.size
    end
end
