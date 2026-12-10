class CreateLeadRoutingRules < ActiveRecord::Migration[7.1]
  def change
    create_table :lead_routing_rules do |t|
      t.references :account, null: false, index: true
      t.references :stage, null: false, index: true
      t.references :inbox, index: true
      t.boolean :vialog_customer, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
  end
end
