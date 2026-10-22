class DiscountsController < ApplicationController
  before_action :authenticate_admin!, except: [:check_discount]

  def index
    @discounts = Discount.all
  end

  def show
    @discount = Discount.find(params[:id])
  end

  def new
    # Prefilled with the default lifetime so the form shows the real expiry date.
    @discount = Discount.new(expires_at: Discount::DEFAULT_LIFETIME.from_now.change(sec: 0))
  end

  def create
    @discount = Discount.new(discount_params)
    @discount.remaining = @discount.amount
    
    if @discount.save
      flash[:notice] = "Created successfully."
      redirect_to dashboard_discounts_path
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @discount = Discount.find(params[:id])
  end

  def update
    @discount = Discount.find(params[:id])

    if @discount.update(params.expect(discount: [:code, :amount, :remaining, :percentage, :game_name, :expires_at]))
      flash[:notice] = "Saved successfully."
      redirect_to dashboard_discounts_path
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @discount = Discount.find(params[:id])
    @discount.destroy
    # Was `discounts_path` (GET /discounts has no route), which 404ed after every delete.
    redirect_to dashboard_discounts_path, notice: "Discount \"#{@discount.code}\" deleted."
  end

  def check_discount
    discount = Discount.find_by(code: params[:code])
    if discount&.available? && discount.valid_for_game?(params[:game])
      render json: { valid: true, percentage: discount.percentage}
    else
      render json: { valid: false }
    end
  end

  private
  
  def discount_params
    params.expect(discount: [:code, :amount, :percentage, :game_name, :expires_at])
  end

end
