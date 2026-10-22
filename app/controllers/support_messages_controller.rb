class SupportMessagesController < ApplicationController
    before_action :authenticate_admin!, only: [:index, :show, :destroy, :update]
    before_action :honeypot_check, only: [:create]
    
    def index
        @support_messages = SupportMessage.includes(:order).order(created_at: :desc)
    end

    def show
        @support_message = SupportMessage.find(params[:id])
    end

    
    def new
        @support_message = SupportMessage.new
        # Read and drop the key so the layout's flash stack doesn't print it
        @sent = flash[:support_message_sent].present?
        flash.delete(:support_message_sent)
    end

    def create
        @support_message = SupportMessage.new(support_message_params)
        if (public_id = params.dig(:support_message, :public_id)).present?
            order = Order.find_by(public_id: public_id)
            @support_message.order = order if order
        end
        if @support_message.save
            flash[:support_message_sent] = true
            redirect_to new_support_message_path
        else
            render :new, status: :unprocessable_entity
        end
    end

    def destroy
        @support_message = SupportMessage.find(params[:id])
        @support_message.destroy
    end

    def update
        @support_message = SupportMessage.find(params[:id])
        @support_message.update!(status: params[:status])
        redirect_to support_message_path(@support_message)
    end

    private
    def support_message_params
        params.expect(support_message: [:title, :email, :message])
    end

end
