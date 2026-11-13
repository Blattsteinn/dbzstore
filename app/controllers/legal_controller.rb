# Terms of Service + Privacy Policy share one LegalPage template (legal/show);
# each action only picks which document's partial it renders.
class LegalController < ApplicationController
  DOCUMENTS = {
    "terms" => {
      title: "Terms of Service",
      meta_description: "Terms of Service for Account Rift — the marketplace for game accounts and in-game items."
    },
    "privacy" => {
      title: "Privacy Policy",
      meta_description: "Privacy Policy for Account Rift — how we collect, use, and protect your information."
    }
  }.freeze

  UPDATED_ON = Date.new(2026, 11, 13)

  def terms
    render_document "terms"
  end

  def privacy
    render_document "privacy"
  end

  private

  def render_document(key)
    @document = key
    @title = DOCUMENTS.fetch(key)[:title]
    @meta_description = DOCUMENTS.fetch(key)[:meta_description]
    @updated_on = UPDATED_ON
    render :show
  end
end
