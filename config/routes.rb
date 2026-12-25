Rails.application.routes.draw do
  # Health check for load balancers and uptime monitors: 200 if the app boots, otherwise 500.
  get "up", to: "rails/health#show", as: :rails_health_check

  # Admin sign-in (the storefront itself is userless).
  # format: false - no /users/sign_in.json twin of the login (see rack_attack.rb).
  devise_for :users, format: false

  # --- Storefront ------------------------------------------------------------

  # The games page is the home page, served directly (no redirect) so the
  # landing page needs no extra round trip. Old /games links get a 301.
  root "games#index"
  get "games", to: redirect("/", status: 301)

  # Products are scoped to a game by its slug, e.g. /dokkan/products.
  get ":game/products",     to: "products#index", as: :game_products
  get ":game/products/:id", to: "products#show",  as: :game_product

  get "instructions", to: "instructions#instructions", as: :instructions
  get "tos",          to: "legal#terms",               as: :tos
  get "privacy",      to: "legal#privacy",             as: :privacy

  # Browsers post Content-Security-Policy violations here (see content_security_policy.rb).
  post "csp-reports", to: "csp_reports#create", format: false

  # --- Checkout & payments ---------------------------------------------------
  # format: false: these are rate-limited by exact path in rack_attack.rb.

  get "discounts/check_discount", to: "discounts#check_discount", as: :check_discount, format: false

  resources :orders, only: [:create, :update, :destroy], format: false do
    get :export, on: :collection
  end
  get "orders/:public_id/cancel", to: "orders#cancel_stripe_checkout", as: :cancel_stripe_checkout_order, format: false

  post "stripe/webhooks", to: "stripe_webhooks#create", as: :stripe_webhooks

  # --- Admin: catalog & content CRUD -----------------------------------------

  # Storefront index/show are the :game routes above.
  resources :products, except: [:index, :show] do
    post  :duplicate,         on: :member
    patch :update_priorities, on: :collection
  end
  resources :games,     only: [:new, :create, :edit, :update, :destroy]
  resources :tags,      only: [:create, :destroy]
  resources :faqs,      except: [:show] # index is the public FAQ page
  resources :response_templates, only: [:new, :create, :edit, :update, :destroy]
  resources :expenses,  only: [:new, :create, :edit, :update, :destroy] do
    get :export, on: :collection
  end
  resources :recurring_expenses, only: [:new, :create, :edit, :update, :destroy]
  resources :discounts, only: [:new, :create, :edit, :update, :destroy]

  # --- Admin: dashboard ------------------------------------------------------

  get "dashboard", to: "dashboard#index", as: :dashboard

  scope "dashboard", controller: :dashboard, as: :dashboard do
    # "productss" is a historical typo in the URL; dashboard_products_path is what callers use.
    get "productss",      action: :products_index, as: :products
    get "games",          action: :games_index,    as: :games
    get "orders",         action: :orders_index,   as: :orders
    get "orders/:id",     action: :order_show,     as: :order
    get "faq_index",      action: :faq_index,      as: :faqs
    get "response_templates", action: :response_templates_index, as: :response_templates
    get "discount_index", action: :discount_index, as: :discounts
    get "analytics",      action: :analytics,      as: :analytics
    get "expenses",       action: :expenses_index, as: :expenses
    get "expenses/:id",   action: :expense_show,   as: :expense

    # Legacy URLs that redirect to analytics.
    get "visitors",      action: :visitors,      as: :visitors
    get "product_views", action: :product_views, as: :product_views
  end

  resource :ai_export, only: [:show], format: false
  resource :two_factor, path: "dashboard/two_factor", only: [:show, :create, :update, :destroy], format: false
end
