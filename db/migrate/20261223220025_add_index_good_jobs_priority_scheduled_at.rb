# frozen_string_literal: true

class AddIndexGoodJobsPriorityScheduledAt < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEXES = {
    index_good_jobs_on_priority_scheduled_at_unfinished: [:priority, :scheduled_at, :id],
    index_good_jobs_on_queue_name_priority_scheduled_at_unfinished: [:queue_name, :scheduled_at, :id]
  }.freeze

  def up
    INDEXES.each do |name, columns|
      # An interrupted concurrent build can leave an invalid index behind.
      existing = connection.indexes(:good_jobs).find { |index| index.name == name.to_s }
      next if existing&.valid?

      remove_index :good_jobs, name: name, algorithm: :concurrently if existing
      add_index :good_jobs, columns, name: name, where: "finished_at IS NULL", algorithm: :concurrently
    end
  end

  def down
    INDEXES.each_key do |name|
      remove_index :good_jobs, name: name, algorithm: :concurrently, if_exists: true
    end
  end
end
