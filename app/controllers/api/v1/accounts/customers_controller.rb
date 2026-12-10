# Clientes (D2): agrupam contatos. Todos os usuários da conta gerenciam (CRM compartilhado, D6).
class Api::V1::Accounts::CustomersController < Api::V1::Accounts::BaseController
  PER_PAGE = 25

  before_action :fetch_customer, except: [:index, :create]

  def index
    scope = Current.account.customers
    if params[:q].present?
      scope = scope.where('customers.name ILIKE :q OR customers.email ILIKE :q OR customers.phone_number ILIKE :q',
                          q: "%#{Customer.sanitize_sql_like(params[:q])}%")
    end
    page = [params[:page].to_i, 1].max
    customers = scope.order(:name, :id).offset((page - 1) * PER_PAGE).limit(PER_PAGE).select(
      'customers.*',
      '(SELECT COUNT(*) FROM contacts WHERE contacts.customer_id = customers.id) AS contacts_count',
      '(SELECT COUNT(*) FROM leads WHERE leads.customer_id = customers.id) AS leads_count'
    )
    render json: {
      payload: customers.map { |c| summary_json(c).merge(contacts_count: c.contacts_count, leads_count: c.leads_count) },
      meta: { count: scope.count, page: page }
    }
  end

  def show
    render json: detail_json
  end

  def create
    @customer = Current.account.customers.create!(customer_params.except(:contact_ids))
    sync_contacts
    render json: detail_json
  end

  def update
    @customer.update!(customer_params.except(:contact_ids))
    sync_contacts
    render json: detail_json
  end

  # Desvincula contatos e leads (dependent: :nullify); não apaga contatos.
  def destroy
    @customer.destroy!
    head :ok
  end

  def add_contact
    contact = Current.account.contacts.find(params[:contact_id])
    @customer.add_contacts!(Contact.where(id: contact.id))
    render json: detail_json
  end

  def remove_contact
    @customer.remove_contacts!(Current.account.contacts.where(id: params[:contact_id]))
    render json: detail_json
  end

  private

  def fetch_customer
    @customer = Current.account.customers.find(params[:id])
  end

  def customer_params
    params.require(:customer).permit(:name, :email, :phone_number, :notes, contact_ids: [])
  end

  # contact_ids, quando enviado, define exatamente os contatos do cliente.
  def sync_contacts
    return unless customer_params.key?(:contact_ids)

    ids = Array(customer_params[:contact_ids]).map(&:to_i)
    @customer.remove_contacts!(@customer.contacts.where.not(id: ids))
    @customer.add_contacts!(Current.account.contacts.where(id: ids))
  end

  def summary_json(customer)
    { id: customer.id, name: customer.name, email: customer.email, phone_number: customer.phone_number }
  end

  def detail_json
    @customer.reload
    contacts = @customer.contacts.with_attached_avatar.order(:name).map do |c|
      { id: c.id, name: c.name, phone_number: c.phone_number, thumbnail: c.avatar_url }
    end
    summary_json(@customer).merge(notes: @customer.notes, contacts: contacts,
                                  leads: LeadCardsBuilder.new(@customer.leads.order(created_at: :desc)).perform)
  end
end
