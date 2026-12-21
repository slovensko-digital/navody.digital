class AddShowLoginReminderToJourneys < ActiveRecord::Migration[7.0]
  def change
    add_column :journeys, :show_login_reminder, :boolean, null: false, default: true
  end
end
