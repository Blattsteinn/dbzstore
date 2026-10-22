class TagsController < ApplicationController
  before_action :authenticate_admin!

  def create
    @tag = Tag.new(tag_params)
    if @tag.save
      flash[:notice] = "Tag \"#{@tag.name}\" created."
    else
      flash[:alert] = "Tag not created: #{@tag.errors.full_messages.to_sentence}."
    end
    redirect_to dashboard_products_path(game_name: @tag.game&.name.to_s, tab: "tags")
  end

  def destroy
    @tag = Tag.includes(:game).find(params[:id])
    @tag.destroy
    flash[:notice] = "Tag \"#{@tag.name}\" deleted."
    redirect_to dashboard_products_path(game_name: @tag.game.name, tab: "tags")
  end

  private

  def tag_params
    params.expect(tag: [:name, :game_id])
  end
end
