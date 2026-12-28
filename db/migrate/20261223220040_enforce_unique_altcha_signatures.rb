# frozen_string_literal: true

class EnforceUniqueAltchaSignatures < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    replace_index(:index_altcha_solutions, :index_altcha_solutions_on_signature, [:signature])
  end

  def down
    replace_index(:index_altcha_solutions_on_signature, :index_altcha_solutions,
                  [:algorithm, :challenge, :salt, :signature, :number])
  end

  private

  def replace_index(old_name, new_name, columns)
    # Keep the existing constraint until the replacement has finished building.
    existing = connection.indexes(:altcha_solutions).find { |index| index.name == new_name.to_s }
    unless existing&.valid? && existing.unique && existing.columns == columns.map(&:to_s)
      remove_index :altcha_solutions, name: new_name, algorithm: :concurrently if existing
      add_index :altcha_solutions, columns, name: new_name, unique: true, algorithm: :concurrently
    end
    remove_index :altcha_solutions, name: old_name, algorithm: :concurrently, if_exists: true
  end
end
