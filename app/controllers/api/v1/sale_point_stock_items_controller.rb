class Api::V1::SalePointStockItemsController < ApplicationController
  before_action :find_sale_point

  def index
    @sale_point_stock_items = SalePointStockItem.where(sale_point_id: @sale_point.id)

    render json: {status: "success", data: {sale_point_stock_items: @sale_point_stock_items}}
  end

  def create
    @sale_point_stock_item = SalePointStockItem.new(sale_point_stock_item_params)
    @sale_point_stock_item.sale_point = @sale_point

    if @sale_point_stock_item.save
      render json: {status: "success", data: {sale_point_stock_item: @sale_point_stock_item}}, status: :created
    else
      render json: {status: "fail", error: {message: "Impossible de créer l'affectation de stock au point de vente"}}, status: :unprocessable_entity
    end
  end

  private

  def find_sale_point
    sale_point_id = params[:sale_point_id] || params.dig(:sale_point_stock_item, :sale_point_id)
    @sale_point = SalePoint.find_by(id: sale_point_id, establishment_id: current_user.current_establishment_id)

    unless @sale_point
      render json: {status: "fail", error: {message: "Point de vente introuvable dans votre établissement"}}, status: :not_found
      return
    end
  end

  def sale_point_stock_item_params
    params.require(:sale_point_stock_item).permit(:stock_item_id, :sale_point_id, :quantity)
  end
end
