class Users::RegistrationsController < Devise::RegistrationsController
  include RackSessionsFix

  respond_to :json

  private

  def respond_with(current_user, _opts = {})
    if resource.persisted?
      # Generate token using Devise and JWT
        token = request.env['warden-jwt_auth.token']

      render json: {
        status: {code: 200, message: 'Inscription réussie.'},
        data: {current_user: UserSerializer.new(current_user).serializable_hash[:data][:attributes], token: token}
      }
    else
      render json: {
        status: {message: "L'utilisateur n'a pas pu être créé."},
        error: {errors: current_user.errors.full_messages}
      }, status: :unprocessable_entity
    end
  end
end
