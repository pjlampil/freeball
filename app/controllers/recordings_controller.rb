class RecordingsController < ApplicationController
  MAX_PART_SIZE = 25.megabytes
  MAX_PART_NUMBER = 10_000

  skip_before_action :authenticate_user!, only: [ :playback ]
  before_action :set_match
  before_action :require_stream_participant!, except: [ :playback ]
  before_action :set_recording, only: [ :upload_part, :complete, :abort, :playback ]

  def create
    unless R2Storage.configured?
      return render json: { error: "Cloud recording is not configured" }, status: :service_unavailable
    end

    content_type = Recording.normalize_content_type(params[:content_type])
    recording = @match.recordings.create!(
      storage_key: Recording.build_storage_key(@match.id, content_type),
      content_type: content_type,
      started_at: Time.current
    )

    begin
      upload_id = R2Storage.create_multipart_upload(key: recording.storage_key, content_type: recording.content_type)
      recording.update!(upload_id: upload_id)
    rescue StandardError
      recording.destroy!
      raise
    end

    render json: {
      id: recording.id,
      upload_id: recording.upload_id,
      content_type: recording.content_type
    }, status: :created
  rescue R2Storage::NotConfigured
    render json: { error: "Cloud recording is not configured" }, status: :service_unavailable
  rescue Aws::S3::Errors::ServiceError => e
    Rails.logger.error("R2 create multipart upload failed: #{e.class}: #{e.message}")
    render json: { error: "Could not start cloud recording" }, status: :bad_gateway
  end

  def upload_part
    unless @recording.recording?
      return render json: { error: "Recording is not active" }, status: :conflict
    end

    part_number = params[:part_number].to_i
    unless part_number.between?(1, MAX_PART_NUMBER)
      return render json: { error: "Invalid part number" }, status: :unprocessable_entity
    end

    body = request.raw_post
    if body.bytesize.zero? || body.bytesize > MAX_PART_SIZE
      return render json: { error: "Invalid chunk size" }, status: :unprocessable_entity
    end

    etag = R2Storage.upload_part(
      key: @recording.storage_key,
      upload_id: @recording.upload_id,
      part_number: part_number,
      body: body
    )
    @recording.append_part!(part_number: part_number, etag: etag, size: body.bytesize)

    render json: {
      part_number: part_number,
      etag: etag,
      byte_size: @recording.byte_size
    }
  rescue Aws::S3::Errors::ServiceError => e
    Rails.logger.error("R2 upload part failed: #{e.class}: #{e.message}")
    render json: { error: "Could not upload recording chunk" }, status: :bad_gateway
  end

  def complete
    unless @recording.recording?
      return render json: { error: "Recording is not active" }, status: :conflict
    end

    parts = @recording.upload_parts
    if parts.empty?
      return render json: { error: "No recording data was uploaded" }, status: :unprocessable_entity
    end

    R2Storage.complete_multipart_upload(
      key: @recording.storage_key,
      upload_id: @recording.upload_id,
      parts: parts
    )

    duration = params[:duration_seconds].to_i
    @recording.update!(
      status: :completed,
      completed_at: Time.current,
      duration_seconds: duration.positive? ? duration : nil
    )

    render json: {
      id: @recording.id,
      status: @recording.status,
      duration_seconds: @recording.duration_seconds,
      playback_url: playback_match_recording_path(@match, @recording)
    }
  rescue Aws::S3::Errors::ServiceError => e
    Rails.logger.error("R2 complete multipart upload failed: #{e.class}: #{e.message}")
    render json: { error: "Could not finalize cloud recording" }, status: :bad_gateway
  end

  def abort
    if @recording.recording? && @recording.upload_id.present?
      R2Storage.abort_multipart_upload(key: @recording.storage_key, upload_id: @recording.upload_id)
      @recording.update!(status: :failed, completed_at: Time.current)
    end

    render json: { id: @recording.id, status: @recording.status }
  rescue Aws::S3::Errors::ServiceError => e
    Rails.logger.error("R2 abort multipart upload failed: #{e.class}: #{e.message}")
    @recording.update!(status: :failed, completed_at: Time.current)
    render json: { id: @recording.id, status: @recording.status }
  end

  def playback
    return head :not_found unless @recording.completed?

    url = R2Storage.presigned_url(key: @recording.storage_key)
    redirect_to url, allow_other_host: true
  rescue R2Storage::NotConfigured
    head :service_unavailable
  end

  private

  def set_match
    @match = Match.find(params[:match_id])
  end

  def set_recording
    @recording = @match.recordings.find(params[:id])
  end

  def require_stream_participant!
    return if @match.player1 == current_user || @match.player2 == current_user

    respond_to do |format|
      format.json { render json: { error: "Not authorized" }, status: :forbidden }
      format.html { redirect_to @match, alert: "Not authorized." }
    end
  end
end
