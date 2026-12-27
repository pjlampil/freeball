class Recording < ApplicationRecord
  ALLOWED_CONTENT_TYPES = %w[ video/webm video/mp4 ].freeze

  belongs_to :match

  enum :status, { recording: 0, completed: 1, failed: 2 }

  validates :storage_key, :content_type, presence: true
  validates :content_type, inclusion: { in: ALLOWED_CONTENT_TYPES }

  def self.normalize_content_type(raw)
    base = raw.to_s.split(";").first.to_s.strip.downcase
    ALLOWED_CONTENT_TYPES.include?(base) ? base : "video/webm"
  end

  def self.build_storage_key(match_id, content_type)
    extension = normalize_content_type(content_type) == "video/mp4" ? "mp4" : "webm"
    timestamp = Time.current.utc.strftime("%Y%m%d%H%M%S")
    "matches/#{match_id}/recordings/#{timestamp}-#{SecureRandom.hex(8)}.#{extension}"
  end

  def append_part!(part_number:, etag:, size:)
    with_lock do
      updated_parts = parts.reject { |part| part["part_number"].to_i == part_number }
      updated_parts << { "part_number" => part_number, "etag" => etag, "size" => size }
      updated_parts.sort_by! { |part| part["part_number"].to_i }
      update!(parts: updated_parts, byte_size: updated_parts.sum { |part| part["size"].to_i })
    end
  end

  def upload_parts
    parts.map { |part| { part_number: part["part_number"].to_i, etag: part["etag"] } }
  end
end
