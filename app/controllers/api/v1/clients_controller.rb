class Api::V1::ClientsController < ApplicationController
  before_action :find_client, only: [:show, :destroy, :update]

  # GET api/v1/clients
  def index
    @clients = Client.where(establishment_id: current_user.current_establishment_id)

    render json: {status: "success", data: {clients: @clients}}
  end

  # GET api/v1/clients/:id
  def show
    render json: {status: "success", data: {client: @client}}
  end

  # POST api/v1/clients
  def create
    @client = Client.new(client_params)
    @client.establishment_id = current_user.current_establishment_id

    unless @client.establishment_id
      render json: { status: "fail", error: { message: "Utilisateur sans établissement actif" } }, status: :unprocessable_entity
      return
    end

    if @client.save
      render json: {status: "success", data: {client: @client}}, status: :created
    else
      validation_errors = @client.errors.full_messages
      main_message = if @client.errors[:phone_number].present?
        "Ce numéro de téléphone existe déjà dans cet établissement"
      else
        "Impossible de créer le client"
      end

      render json: {
        status: "fail",
        error: {
          message: main_message,
          errors: validation_errors
        }
      }, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    render json: {status: "fail", error: {message: "Un client avec ce numéro de téléphone existe déjà."}}, status: :unprocessable_entity
  end

  # DELETE api/v1/clients/:id
  def destroy
    @client.destroy
  end

  # UPDATE api/v1/clients/:id
  def update
    if @client.update(client_params)
      render json: {status:"success", data: {client: @client}}
    else
      validation_errors = @client.errors.full_messages
      main_message = if @client.errors[:phone_number].present?
        "Ce numéro de téléphone existe déjà dans cet établissement"
      else
        "Impossible de mettre à jour le client"
      end

      render json: {
        status: "fail",
        error: {
          message: main_message,
          errors: validation_errors
        }
      }, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    render json: {status: "fail", error: {message: "Un client avec ce numéro de téléphone existe déjà."}}, status: :unprocessable_entity
  end

  private

  # Find client by his id
  def find_client
    @client = Client.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: {status: "fail", error:{message: "Client avec l'identifiant #{params[:id]} introuvable"}}, status: :not_found
  end

  # Permit client request params
  def client_params
    params.require(:client).permit(:name, :phone_number, :is_partener, :credit)
  end
end
