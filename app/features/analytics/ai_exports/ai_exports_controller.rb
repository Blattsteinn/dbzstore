class AiExportsController < ApplicationController
  before_action :authenticate_admin!

  def show
    send_data AiExport.new.to_json, filename: "account-rift-for-ai-#{Date.current}.json", type: "application/json"
  end
end
