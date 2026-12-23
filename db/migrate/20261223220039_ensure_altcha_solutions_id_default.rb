# frozen_string_literal: true

# Databases loaded from db/structure.sql before it was fixed have the
# altcha_solutions id sequence but not the column default, so every altcha
# verification fails with a NOT NULL violation. Databases built by running
# the migrations already have the default, so this is a no-op for them.
class EnsureAltchaSolutionsIdDefault < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      ALTER TABLE altcha_solutions
        ALTER COLUMN id SET DEFAULT nextval('altcha_solutions_id_seq'::regclass)
    SQL
  end

  def down
    # Keep the default: removing it would only bring the bug back.
  end
end
