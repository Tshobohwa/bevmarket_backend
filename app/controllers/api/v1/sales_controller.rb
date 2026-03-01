class Api::V1::SalesController < ApplicationController
  before_action :find_current_employee, only: [:index]
  # GET api/v1/sales
  def index
    # Use includes to prevent N+1 query issues and load associated records
    @sales = Sale.includes(:client, :user, sale_items: :stock_item).order(created_at: :desc)

    # Filter by date range if from and to parameters are present
    if valid_date?(params[:from]) && valid_date?(params[:to])
      from_date = Date.parse(params[:from])
      to_date = Date.parse(params[:to])
      
      if @current_employee["role"] == "admin"
        @sales = @sales.where(created_at: from_date.beginning_of_day..to_date.end_of_day, establishment_id: current_user.current_establishment_id)
      elsif @current_employee["role"] == "employee"
        @sales = @sales.where(created_at: from_date.beginning_of_day..to_date.end_of_day, establishment_id: current_user.current_establishment_id, sale_point_id: @current_employee["sale_point_id"])
      end
      
      render json: {
        status: "success",
        data: {
          sales: @sales.as_json(include: {
            client: {},
            user: {},
            sale_items: { include: {stock_item: {include: :item}} }
          })
        }
      }
      return
    # Filter by single date if date parameter is present
    elsif valid_date?(params[:date])
      current_date = Date.parse(params[:date])
      
      if @current_employee["role"] == "admin"
        @sales = @sales.where(created_at: current_date.beginning_of_day..current_date.end_of_day, establishment_id: current_user.current_establishment_id)
      elsif @current_employee["role"] == "employee"
        @sales = @sales.where(created_at: current_date.beginning_of_day..current_date.end_of_day, establishment_id: current_user.current_establishment_id, sale_point_id: @current_employee["sale_point_id"])
      end
      
      render json: {
        status: "success",
        data: {
          sales: @sales.as_json(include: {
            client: {},
            user: {},
            sale_items: { include: {stock_item: {include: :item}} }
          })
        }
      }
      return
    else
      # No valid date parameters provided
      render json: {status: "success", data: {sales: []}}
      return
    end
  end

  # GET api/v1/sales/:id
  def show
    @sale = Sale.includes(:client, :user, sale_items: :stock_item).find(params[:id])

    render json: {status: "success", data: {sale: @sale.as_json(include: {client: {}, user: {}, sale_items: {include: :stock_item}})}}

  rescue ActiveRecord::RecordNotFound
    render json: {status: "fail", error: {message: "Vente introuvable"}}, status: :not_found
  end

  # POST api/v1/sales
  def create
    # Extract the sale items array from the request params
    sale_items = sale_params[:sale_items]

    # Verify if sale item quantity is less than stock item quantity else render error unprocessable entity
    sale_items.each do |sale_item|
      stock_item = StockItem.find(sale_item[:stock_item_id])
      if stock_item[:quantity] < sale_item[:quantity]
        render json: { status: "fail", error: {message: "Stock insuffisant pour cet article", stock_item: stock_item}}, status: :unprocessable_entity
        return
      end
    end

    client = Client.find(sale_params[:client_id])

    client.update({credit: client[:credit] + sale_params[:credit]})
    # Create the sale
    sale = Sale.new(user_id: sale_params[:user_id], client_id: sale_params[:client_id], sale_point_id: sale_params[:sale_point_id])
    sale.establishment_id = current_user.current_establishment_id

    if sale.save
      # Create the sale items of that sale and subtract the quantity of the stock items
      sale_items.each do |sale_item|
        # Create each sale item
        SaleItem.create(stock_item_id: sale_item[:stock_item_id], sale_id: sale[:id], quantity: sale_item[:quantity], unit_sale_price: sale_item[:unit_sale_price])
        StockMovement.create(stock_item_id: sale_item[:stock_item_id], quantity: sale_item[:quantity], unit_price: sale_item[:unit_sale_price], movement_type: "sale", establishment_id: current_user.current_establishment_id)

        # Subtract the quantity of the sale item
        stock_item = StockItem.find(sale_item[:stock_item_id])
        new_quantity = stock_item[:quantity] - sale_item[:quantity]

        # Update the stock item new quantity in the database
        stock_item.update({quantity: new_quantity})
      end

      # Select joined sale, client, user, and sale item for rendering
      @sale = Sale.includes(:client, :user, :sale_items).find(sale[:id])

      # Select stock items for rendering since their quantities have been updated
      @stock_items = StockItem.includes(:item).all

      # Render the sale and the stock items in a json response
      render json: {
        status: "success",
        data: {
          sale: @sale.as_json(include: [:client, :user,
          sale_items: { include: {stock_item: {include: :item}} }
          ]),
          stock_items: @stock_items
        }
      }, status: :created
    else
      render json: {status: "fail", error: {message: "Impossible de créer la vente"}}, status: :unprocessable_entity
    end
  end

  private

  # Permit new sale params
  def sale_params
    params.require(:sale).permit(:user_id, :credit, :client_id, :sale_point_id, sale_items: [:quantity, :stock_item_id, :unit_sale_price])
  end

  def valid_date?(date_string)
    Date.iso8601(date_string) rescue false
  end

  def find_current_employee
    @current_employee = Employee.find_by(user_id: current_user.id)
    unless @current_employee
      render json: {status: "fail", error: {message: "Employé introuvable"}}, status: :not_found
      return
    end
  end
end
