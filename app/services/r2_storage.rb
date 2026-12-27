require "aws-sdk-s3"

class R2Storage
  class NotConfigured < StandardError; end

  class << self
    def configured?
      [ access_key_id, secret_access_key, bucket, endpoint ].all?(&:present?)
    end

    def create_multipart_upload(key:, content_type:)
      client.create_multipart_upload(
        bucket: bucket, key: key, content_type: content_type
      ).upload_id
    end

    def upload_part(key:, upload_id:, part_number:, body:)
      client.upload_part(
        bucket: bucket, key: key, upload_id: upload_id,
        part_number: part_number, body: body
      ).etag
    end

    def complete_multipart_upload(key:, upload_id:, parts:)
      client.complete_multipart_upload(
        bucket: bucket, key: key, upload_id: upload_id,
        multipart_upload: { parts: parts }
      )
    end

    def abort_multipart_upload(key:, upload_id:)
      client.abort_multipart_upload(bucket: bucket, key: key, upload_id: upload_id)
    end

    def presigned_url(key:, expires_in: 6.hours.to_i)
      Aws::S3::Presigner.new(client: client).presigned_url(
        :get_object, bucket: bucket, key: key, expires_in: expires_in
      ).to_s
    end

    def client
      @client ||= build_client
    end

    def reset!
      @client = nil
    end

    private

    def build_client
      raise NotConfigured, "Cloudflare R2 credentials are not configured" unless configured?

      Aws::S3::Client.new(
        access_key_id: access_key_id,
        secret_access_key: secret_access_key,
        endpoint: endpoint,
        region: region,
        force_path_style: true
      )
    end

    def credential(name, env_name)
      Rails.application.credentials.dig(:r2, name).presence || ENV[env_name].presence
    end

    def access_key_id = credential(:access_key_id, "R2_ACCESS_KEY_ID")
    def secret_access_key = credential(:secret_access_key, "R2_SECRET_ACCESS_KEY")
    def bucket = credential(:bucket, "R2_BUCKET")
    def endpoint = credential(:endpoint, "R2_ENDPOINT")
    def region = credential(:region, "R2_REGION") || "auto"
  end
end
