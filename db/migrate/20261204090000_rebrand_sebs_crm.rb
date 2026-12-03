# Rebranding: as instalações existentes guardam no banco os valores padrão
# antigos (o ConfigLoader só aplica o YAML a configs novas). Troca apenas o que
# ainda está no padrão antigo, preservando o que o super admin personalizou.
class RebrandSebsCrm < ActiveRecord::Migration[7.1]
  CHANGES = {
    'INSTALLATION_NAME' => %w[Chatwoot Sebs\ CRM],
    'BRAND_NAME' => %w[Chatwoot Sebs\ CRM],
    'BRAND_URL' => %w[https://www.chatwoot.com https://sebstecnologia.com.br],
    'WIDGET_BRAND_URL' => %w[https://www.chatwoot.com https://sebstecnologia.com.br],
    'TERMS_URL' => %w[https://www.chatwoot.com/terms-of-service https://sebstecnologia.com.br],
    'PRIVACY_URL' => %w[https://www.chatwoot.com/privacy-policy https://sebstecnologia.com.br]
  }.freeze

  def up
    CHANGES.each do |name, (old_value, new_value)|
      config = InstallationConfig.find_by(name: name)
      next unless config && config.value == old_value

      config.value = new_value
      config.save!
    end
    GlobalConfig.clear_cache
  end

  def down; end
end
