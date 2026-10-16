# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
# Controllers load lazily (controllers/index.js) and aren't modulepreloaded, so
# storefront pages don't download admin/product-page JS. Only the loader entry
# is preloaded (explicit pins of other controllers get overridden by pin_all_from).
pin_all_from "app/javascript/controllers", under: "controllers", preload: false
pin "controllers/index", preload: true
