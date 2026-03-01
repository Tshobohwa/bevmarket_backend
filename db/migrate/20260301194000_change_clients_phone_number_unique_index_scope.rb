class ChangeClientsPhoneNumberUniqueIndexScope < ActiveRecord::Migration[7.1]
  def change
    remove_index :clients, name: "index_clients_on_phone_number"
    add_index :clients, [:establishment_id, :phone_number], unique: true, name: "index_clients_on_establishment_id_and_phone_number"
  end
end
