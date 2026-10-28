class RenameOrdersDiscordToContactInformation < ActiveRecord::Migration[8.1]
  # The optional checkout field takes any handle (Instagram, Discord, ...), not just Discord.
  def change
    rename_column :orders, :discord, :contact_information
  end
end
