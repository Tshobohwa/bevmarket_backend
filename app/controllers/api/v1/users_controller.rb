class Api::V1::UsersController < ApplicationController
  before_action :find_user, only: [:update, :destroy, :show]

  # GET api/v1/users
  def index
    @unemployed_users = User.where(is_employed: false)
    render json: {status: 'success', data: {unemployed_users: @unemployed_users}}
  end

  def get_current_user
    @user = User.find()

  end

  # GET api/v1/users/:id
  def show
      if @user.is_employed
        @employee = Employee.find_by({user_id: @user[:id], establishment_id: @user[:current_establishment_id]})

        render json: {status: "success", data: {user: @user, employee: @employee}}
      else
        render json: {status: "success", data: {user: @user}}
      end
  end

  # POST api/v1/users
  def create
    @user = User.new(user_params)

    if @user.save
      render json: { status: 'success', data: {user: @user } }, status: :created
    else
      render json: {status: 'fail', error: {message: "Impossible de créer l'utilisateur" } }, status: :unprocessable_entity
    end
  end

  # UPDATE api/v1/users/:id
  def update
    if @user.update(user_params)
      render json: {status: "success", data: { user: @user } }
    else
      render json: {status: "fail", error: {message: "Impossible de mettre à jour l'utilisateur"}}, status: :unprocessable_entity
    end
  end

  # DELETE api/v1/:id
  def destroy
    @user.destroy
  end

  private

  # find user by id param
  def find_user
      @user = User.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: {status:'fail', error: {message: 'Utilisateur introuvable'}}, status: :not_found
  end

  # Serialize user params
  def user_params
    params.require(:user).permit(:name, :email)
  end

  def current_user_params
    params.require(:user).permit(:user_id, :current_establishment_id)
  end
end
