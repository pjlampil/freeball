class CreateRecordings < ActiveRecord::Migration[8.1]
  def change
    create_table :recordings do |t|
      t.references :match, null: false, foreign_key: true
      t.string :storage_key, null: false
      t.string :upload_id
      t.integer :status, null: false, default: 0
      t.string :content_type, null: false, default: "video/webm"
      t.jsonb :parts, null: false, default: []
      t.bigint :byte_size, null: false, default: 0
      t.integer :duration_seconds
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps
    end

    add_index :recordings, :storage_key, unique: true
  end
end
