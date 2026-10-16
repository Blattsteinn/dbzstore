namespace :images do
  desc "Preprocess all image variants: product images (600 thumbnail, 1200 display, 1600 hero) and game art (600 thumb, 1200 tile)"
  task backfill_variants: :environment do
    count = ProductImage.count
    puts "Preprocessing variants for #{count} product image(s)..."

    ProductImage.find_each do |image|
      ProcessImageVariantsJob.perform_now(image.id)
    end

    games = Game.joins(:image_attachment)
    puts "Preprocessing variants for #{games.count} game image(s)..."

    games.find_each do |game|
      game.image.variant(:thumb).processed
      game.image.variant(:tile).processed
    end

    puts "Done."
  end
end
