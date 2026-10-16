class InstructionsController < ApplicationController
  # Delivery page languages, in LanguageSelect order. Copy: config/locales/delivery.yml
  LANGUAGES = {
    "en" => "English",
    "de" => "Deutsch",
    "fr" => "Français",
    "it" => "Italiano",
    "es" => "Español"
  }.freeze

  def instructions
    @email = "dokkanriftmanagement@tuta.com"
    @username = "@dokkanarnis"
    @locale = LANGUAGES.key?(params[:locale]) ? params[:locale] : "en"
  end
end
