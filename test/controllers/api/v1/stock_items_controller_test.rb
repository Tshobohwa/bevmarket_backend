require "test_helper"

class Api::V1::StockItemsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:admin_user)
    sign_in @user
  end

  test "index returns stock items for current establishment" do
    get api_v1_stock_items_url
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "success", json["status"]
    assert json["data"]["stock_items"].is_a?(Array)
  end

  test "show returns a stock item" do
    stock_item = stock_items(:beer_stock)
    get api_v1_stock_item_url(stock_item)
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "success", json["status"]
  end

  test "show returns not found for invalid id" do
    get api_v1_stock_item_url(id: 999999)
    assert_response :not_found
  end

  test "update with is_adding_to_stock mode adds quantity" do
    stock_item = stock_items(:beer_stock)
    original_quantity = stock_item.quantity
    add_quantity = 20

    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_adding_to_stock",
      stock_item: { quantity: add_quantity, unit_buy_price: 550 }
    }, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "success", json["status"]

    stock_item.reload
    assert_equal original_quantity + add_quantity, stock_item.quantity
  end

  test "update with is_adding_to_stock creates stock movement" do
    stock_item = stock_items(:beer_stock)
    assert_difference("StockMovement.count", 1) do
      patch api_v1_stock_item_url(stock_item), params: {
        update_mode: "is_adding_to_stock",
        stock_item: { quantity: 10, unit_buy_price: 500 }
      }, as: :json
    end
  end

  test "update with is_updating_price mode updates prices" do
    stock_item = stock_items(:beer_stock)
    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_updating_price",
      stock_item: { unit_sale_price: 700, reduction_sale_price: 650 }
    }, as: :json
    assert_response :success
    stock_item.reload
    assert_equal 700, stock_item.unit_sale_price
    assert_equal 650, stock_item.reduction_sale_price
  end

  test "update without mode returns error" do
    stock_item = stock_items(:beer_stock)
    patch api_v1_stock_item_url(stock_item), params: {
      stock_item: { quantity: 10 }
    }, as: :json
    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert_match(/mode de mise à jour/i, json["error"]["message"])
  end

  # --- is_correcting_quantity tests ---

  test "admin can correct stock item quantity" do
    stock_item = stock_items(:beer_stock)
    new_quantity = 75

    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_correcting_quantity",
      stock_item: { quantity: new_quantity }
    }, as: :json

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "success", json["status"]

    stock_item.reload
    assert_equal new_quantity, stock_item.quantity
  end

  test "correcting quantity creates a correction stock movement" do
    stock_item = stock_items(:beer_stock)

    assert_difference("StockMovement.count", 1) do
      patch api_v1_stock_item_url(stock_item), params: {
        update_mode: "is_correcting_quantity",
        stock_item: { quantity: 42 }
      }, as: :json
    end

    movement = StockMovement.last
    assert_equal "correction", movement.movement_type
    assert_equal 42, movement.quantity
    assert_equal stock_item.id, movement.stock_item_id
  end

  test "non-admin cannot correct stock item quantity" do
    sign_out @user
    employee_user = users(:employee_user)
    sign_in employee_user

    stock_item = stock_items(:beer_stock)
    original_quantity = stock_item.quantity

    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_correcting_quantity",
      stock_item: { quantity: 999 }
    }, as: :json

    assert_response :forbidden
    json = JSON.parse(response.body)
    assert_match(/administrateur/i, json["error"]["message"])

    stock_item.reload
    assert_equal original_quantity, stock_item.quantity
  end

  test "correcting quantity with negative value returns error" do
    stock_item = stock_items(:beer_stock)
    original_quantity = stock_item.quantity

    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_correcting_quantity",
      stock_item: { quantity: -5 }
    }, as: :json

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert_match(/invalide/i, json["error"]["message"])

    stock_item.reload
    assert_equal original_quantity, stock_item.quantity
  end

  test "admin can correct quantity to zero" do
    stock_item = stock_items(:beer_stock)

    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_correcting_quantity",
      stock_item: { quantity: 0 }
    }, as: :json

    assert_response :success
    stock_item.reload
    assert_equal 0, stock_item.quantity
  end

  test "correcting quantity does not change prices" do
    stock_item = stock_items(:beer_stock)
    original_sale_price = stock_item.unit_sale_price
    original_buy_price = stock_item.last_unit_buy_price
    original_avg_price = stock_item.average_unit_buy_price

    patch api_v1_stock_item_url(stock_item), params: {
      update_mode: "is_correcting_quantity",
      stock_item: { quantity: 55 }
    }, as: :json

    assert_response :success
    stock_item.reload
    assert_equal original_sale_price, stock_item.unit_sale_price
    assert_equal original_buy_price, stock_item.last_unit_buy_price
    assert_equal original_avg_price, stock_item.average_unit_buy_price
  end
end
