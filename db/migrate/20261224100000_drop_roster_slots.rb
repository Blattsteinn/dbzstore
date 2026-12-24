class DropRosterSlots < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    attachments = ActiveStorage::Attachment.where(record_type: "RosterSlot")
    blobs = ActiveStorage::Blob.where(id: attachments.pluck(:blob_id)).to_a

    transaction do
      attachments.delete_all
      drop_table :roster_slots, if_exists: true
    end

    blobs.each(&:purge_later)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
