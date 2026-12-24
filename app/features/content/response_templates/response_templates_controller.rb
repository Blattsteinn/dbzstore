class ResponseTemplatesController < ApplicationController
  before_action :authenticate_admin!

  def new
    @response_template = ResponseTemplate.new
  end

  def create
    @response_template = ResponseTemplate.new(response_template_params)
    if @response_template.save
      redirect_to dashboard_response_templates_path
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @response_template = ResponseTemplate.find(params[:id])
  end

  def update
    @response_template = ResponseTemplate.find(params[:id])
    if @response_template.update(response_template_params)
      redirect_to dashboard_response_templates_path
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    ResponseTemplate.find(params[:id]).destroy
    redirect_to dashboard_response_templates_path
  end

  private

  def response_template_params
    params.expect(response_template: [ :title, :text ])
  end
end
