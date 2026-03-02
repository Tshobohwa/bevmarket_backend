class Api::V1::StockItemsController < ApplicationController
  before_action :find_stock_item, only: [:update, :destroy, :show]
  before_action :update_mode, only: [:update]
  # GET api/v1/stock_items
  def index
    @stock_items = StockItem.includes(:item)
                            .where(items: { establishment_id: current_user.current_establishment_id })

    render json: { status: 'success', data: { stock_items: @stock_items.as_json(include: :item) } }
  end


  # GET api/v1/stock_items/:id
  def show
    render json: {status: "success", stock_item: @stock_item}
  end

  # POST api/v1/stock_items
  def create
    @stock_item = StockItem.new(stock_item_params)

    if @stock_item.save
      render json: {status: 'success', data: {stock_item: @stock_item}}, status: :created
    else
      render json: {status: 'fail', error: {message: "Impossible de créer le stock"}}, status: :unprocessable_entity
    end
  end

  # UPDATE api/v1/stock_items/:id
  def update
    # update either the sale prices or the stock quantity according to the update mode
    case @update_mode
    # update the quantity
    when 'is_adding_to_stock'
      # Add available quantity to new quantity
      quantity = stock_item_params[:quantity] + @stock_item[:quantity]

      # set the last unit buy price to the unit buy price of the request
      last_unit_buy_price = stock_item_params[:unit_buy_price]
      StockMovement.create(stock_item_id: @stock_item[:id], quantity: stock_item_params[:quantity], movement_type: "purchase", establishment_id: current_user.current_establishment_id, unit_price: stock_item_params[:unit_buy_price])

      # Calculate the average unit buy price
      # by getting the average between the unit buy price
      # and quantity of the request and those of the database
      average_unit_buy_price = ((stock_item_params[:unit_buy_price] * stock_item_params[:quantity] + @stock_item[:average_unit_buy_price] * @stock_item[:quantity]) / (@stock_item[:quantity] + stock_item_params[:quantity])).round(2)

      # Update the stock item in the database
      if @stock_item.update({quantity: quantity, last_unit_buy_price: last_unit_buy_price, average_unit_buy_price: average_unit_buy_price})
        render json: {status: "success", data: {stock_item: @stock_item.as_json(include: :item)}}
      else
        render json: {status: "fail", error: {message: "Impossible de mettre à jour le stock"}}, status: :unprocessable_entity
      end
    # Update the sale prices
    when 'is_updating_price'
      # update only unit sale price and reduction unit sale price
      if  @stock_item.update({unit_sale_price: stock_item_params[:unit_sale_price], reduction_sale_price: stock_item_params[:reduction_sale_price]})
        render json: {status: "success", data: {stock_item: @stock_item.as_json(include: :item)}}
      else
        render json: {status: "fail", error: {message: "Impossible de mettre à jour le stock"}}, status: :unprocessable_entity
      end
    # Correct the quantity (admin only) — used when admin entered the wrong quantity
    when 'is_correcting_quantity'
      get_current_employee
      return unless @current_employee

      unless @current_employee.role == "admin"
        render json: {status: "fail", error: {message: "Seul un administrateur peut corriger la quantité"}}, status: :forbidden
        return
      end

      new_quantity = stock_item_params[:quantity]
      if new_quantity.nil? || new_quantity < 0
        render json: {status: "fail", error: {message: "Quantité invalide"}}, status: :unprocessable_entity
        return
      end

      if @stock_item.update(quantity: new_quantity)
        StockMovement.create(
          stock_item_id: @stock_item.id,
          quantity: new_quantity,
          movement_type: "correction",
          establishment_id: current_user.current_establishment_id,
          unit_price: @stock_item.last_unit_buy_price
        )
        render json: {status: "success", data: {stock_item: @stock_item.as_json(include: :item)}}
      else
        render json: {status: "fail", error: {message: "Impossible de corriger la quantité"}}, status: :unprocessable_entity
      end
    else
      # render unprocessable entity when no update mode provided
      render json: {status: "fail", error: {message: "Veuillez préciser le mode de mise à jour"}}, status: :unprocessable_entity
    end
  end

  # DELETE api/v1/stock_items
  def destroy
    @stock_item.destroy
  end

  private

  def find_stock_item
    @stock_item = StockItem.find(params[:id])
  rescue ActiveRecord::RecordNotFound
      render json: {status: "fail", error: { message: "Stock introuvable" } }, status: :not_found
  end

  def stock_item_params
    params.require(:stock_item).permit(:item_id, :reduction_sale_price, :unit_buy_price, :unit_sale_price, :quantity)
  end

  # Select if it is updating the price, or it is adding to stock
  def update_mode
    @update_mode = params[:update_mode]
  end
end
