class Api::V1::SalesController < ApplicationController
  before_action :find_current_employee, only: [:index]
  # GET api/v1/sales
  def index
    sales_scope = Sale.includes(:client, :user, sale_items: { stock_item: :item })
                      .where(establishment_id: current_user.current_establishment_id)
                      .order(created_at: :desc)

    case @current_employee.role
    when "admin"
      # Keep establishment-wide scope
    when "employee"
      sales_scope = sales_scope.where(sale_point_id: @current_employee.sale_point_id)
    else
      render json: { status: "fail", error: { message: "Rôle d'employé invalide" } }, status: :forbidden
      return
    end

    if params[:from].present? || params[:to].present?
      unless valid_date?(params[:from]) && valid_date?(params[:to])
        render json: { status: "fail", error: { message: "Format de date invalide" } }, status: :unprocessable_entity
        return
      end

      from_date = Date.iso8601(params[:from])
      to_date = Date.iso8601(params[:to])
      sales_scope = sales_scope.where(created_at: from_date.beginning_of_day..to_date.end_of_day)
    elsif params[:date].present?
      unless valid_date?(params[:date])
        render json: { status: "fail", error: { message: "Format de date invalide" } }, status: :unprocessable_entity
        return
      end

      current_date = Date.iso8601(params[:date])
      sales_scope = sales_scope.where(created_at: current_date.beginning_of_day..current_date.end_of_day)
    end

    render json: {
      status: "success",
      data: {
        sales: sales_scope.as_json(include: {
          client: {},
          user: {},
          sale_items: { include: { stock_item: { include: :item } } }
        })
      }
    }
  rescue ArgumentError
    render json: { status: "fail", error: { message: "Format de date invalide" } }, status: :unprocessable_entity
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
    raw_sale_items = sale_params[:sale_items]
    if raw_sale_items.blank?
      render json: { status: "fail", error: { message: "Au moins un article est requis pour la vente" } }, status: :unprocessable_entity
      return
    end

    sale_items = raw_sale_items.map do |sale_item|
      quantity = BigDecimal(sale_item[:quantity].to_s)
      unit_sale_price = BigDecimal(sale_item[:unit_sale_price].to_s)

      if quantity <= 0 || unit_sale_price <= 0
        render json: { status: "fail", error: { message: "Quantité ou prix unitaire invalide" } }, status: :unprocessable_entity
        return
      end

      {
        stock_item_id: sale_item[:stock_item_id],
        quantity: quantity,
        unit_sale_price: unit_sale_price
      }
    end
    return if performed?

    sale = nil

    ActiveRecord::Base.transaction do
      sale_items.each do |sale_item|
        stock_item = StockItem.find(sale_item[:stock_item_id])
        if stock_item[:quantity] < sale_item[:quantity]
          render json: { status: "fail", error: {message: "Stock insuffisant pour cet article", stock_item: stock_item}}, status: :unprocessable_entity
          raise ActiveRecord::Rollback
        end
      end
      return if performed?

      client = Client.find(sale_params[:client_id])
      credit = BigDecimal(sale_params[:credit].presence || "0")
      client.update!(credit: BigDecimal(client[:credit].to_s) + credit)

      sale = Sale.new(user_id: sale_params[:user_id], client_id: sale_params[:client_id], sale_point_id: sale_params[:sale_point_id])
      sale.establishment_id = current_user.current_establishment_id
      sale.save!

      sale_items.each do |sale_item|
        SaleItem.create!(
          stock_item_id: sale_item[:stock_item_id],
          sale_id: sale[:id],
          quantity: sale_item[:quantity],
          unit_sale_price: sale_item[:unit_sale_price]
        )
        StockMovement.create!(
          stock_item_id: sale_item[:stock_item_id],
          quantity: sale_item[:quantity],
          unit_price: sale_item[:unit_sale_price],
          movement_type: "sale",
          establishment_id: current_user.current_establishment_id
        )

        stock_item = StockItem.find(sale_item[:stock_item_id])
        new_quantity = BigDecimal(stock_item[:quantity].to_s) - sale_item[:quantity]
        stock_item.update!(quantity: new_quantity)
      end
    end
    return if performed?

    @sale = Sale.includes(:client, :user, :sale_items).find(sale[:id])
    @stock_items = StockItem.includes(:item).all

    render json: {
      status: "success",
      data: {
        sale: @sale.as_json(include: [:client, :user,
        sale_items: { include: {stock_item: {include: :item}} }
        ]),
        stock_items: @stock_items
      }
    }, status: :created
  rescue ArgumentError
    render json: { status: "fail", error: { message: "Valeurs numériques invalides pour la vente" } }, status: :unprocessable_entity
  rescue ActiveRecord::RecordNotFound
    render json: { status: "fail", error: { message: "Ressource introuvable pour créer la vente" } }, status: :unprocessable_entity
  rescue ActiveRecord::RecordInvalid
    render json: { status: "fail", error: { message: "Impossible de créer la vente" } }, status: :unprocessable_entity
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
