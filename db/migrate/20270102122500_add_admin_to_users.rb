class AddAdminToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :admin, :boolean, default: false, null: false
    User.reset_column_information
    User.where(email: 'setup@xwsg.com').update_all(admin: true)
  end

  def down
    remove_column :users, :admin
  end
end
