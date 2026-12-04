# == Schema Information
#
# Table name: customers
#
#  id           :bigint           not null, primary key
#  email        :string
#  name         :string           not null
#  notes        :text
#  phone_number :string
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  account_id   :bigint           not null
#
# Cliente (D2): agrupa vários contatos da mesma pessoa/empresa. Não é o Company do Chatwoot.
class Customer < ApplicationRecord
  belongs_to :account
  has_many :contacts, dependent: :nullify
  has_many :leads, dependent: :nullify

  validates :name, presence: true

  # leads.customer_id é denormalizado: acompanha o contato.
  def add_contacts!(contact_scope)
    transaction do
      contact_scope.update_all(customer_id: id)
      Lead.where(contact_id: contact_scope.select(:id)).update_all(customer_id: id)
    end
  end

  def remove_contacts!(contact_scope)
    transaction do
      scope = contact_scope.where(customer_id: id)
      Lead.where(contact_id: scope.select(:id)).update_all(customer_id: nil)
      scope.update_all(customer_id: nil)
    end
  end
end
