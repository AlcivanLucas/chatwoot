# Reordena registros numa query só: ids na ordem desejada viram position 0..n-1.
# Chamado sobre uma relação já escopada (ex.: Current.account.kanban_pipelines.reorder_by_ids!(ids)),
# então ids de outra conta/etapa são ignorados.
module KanbanPositionable
  extend ActiveSupport::Concern

  class_methods do
    def reorder_by_ids!(ids)
      ids = Array(ids).map(&:to_i)
      return if ids.empty?

      cases = ids.each_with_index.map { |id, i| "WHEN #{id} THEN #{i}" }.join(' ')
      unscope(:order).where(id: ids).update_all("position = CASE #{table_name}.id #{cases} END")
    end
  end
end
