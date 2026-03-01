class Users::SessionsController < Devise::SessionsController
  include RackSessionsFix
  skip_before_action :authenticate_user!

  respond_to :json

  private

  def respond_with(current_user, _opts = {})
    # Generate token using Devise and JWT
    token = request.env['warden-jwt_auth.token']

    render json: {
      status: {
        code: 200, message: 'Connexion réussie.',
        data: { user: UserSerializer.new(current_user).serializable_hash[:data][:attributes], token: token }
      }
    }, status: :ok
  end
  def respond_to_on_destroy
    if request.headers['Authorization'].present?
      jwt_payload = JWT.decode(request.headers['Authorization'].split(' ').last, Rails.application.credentials.devise_jwt_secret_key!).first
      current_user = User.find(jwt_payload['sub'])
    end

    if current_user
      render json: {
        status: 200,
        message: 'Déconnexion réussie.'
      }, status: :ok
    else
      render json: {
        status: 401,
        message: "Aucune session active trouvée."
      }, status: :unauthorized
    end
  end
end
