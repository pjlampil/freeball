require "test_helper"

class RecordingsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  class FakeR2Client
    UploadResponse = Struct.new(:upload_id)
    UploadPartResponse = Struct.new(:etag)

    attr_reader :calls, :uploaded_parts

    def initialize
      @calls = []
      @uploaded_parts = []
    end

    def create_multipart_upload(params)
      @calls << [ :create_multipart_upload, params ]
      UploadResponse.new("upload-123")
    end

    def upload_part(params)
      @calls << [ :upload_part, params ]
      @uploaded_parts << params
      UploadPartResponse.new("\"etag-#{params[:part_number]}\"")
    end

    def complete_multipart_upload(params)
      @calls << [ :complete_multipart_upload, params ]
      true
    end

    def abort_multipart_upload(params)
      @calls << [ :abort_multipart_upload, params ]
      true
    end
  end

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", password: "password")
    @bob = User.create!(name: "Bob", email: "bob@example.com", password: "password")
    @charlie = User.create!(name: "Charlie", email: "charlie@example.com", password: "password")
    @match = Match.create!(
      player1: @alice, player2: @bob,
      scoring_mode: :granular, status: :in_progress, match_format: :standard
    )
    @fake_r2 = FakeR2Client.new
    @previous_client = R2Storage.instance_variable_get(:@client)
    R2Storage.instance_variable_set(:@client, @fake_r2)
    @previous_configured = R2Storage.method(:configured?)
    R2Storage.define_singleton_method(:configured?) { true }
    sign_in @alice
  end

  teardown do
    R2Storage.instance_variable_set(:@client, @previous_client)
    R2Storage.define_singleton_method(:configured?, @previous_configured)
  end

  test "starting a recording initiates an R2 multipart upload" do
    post match_recordings_path(@match),
      params: { content_type: "video/webm;codecs=vp9,opus" }, as: :json

    assert_response :created
    body = response.parsed_body
    recording = Recording.find(body["id"])

    assert_equal "upload-123", recording.upload_id
    assert recording.recording?
    assert_equal "video/webm", recording.content_type
    assert_match(/\.webm\z/, recording.storage_key)
    assert_equal @match, recording.match
    assert_equal "video/webm", @fake_r2.calls.first[1][:content_type]
    assert_equal recording.storage_key, @fake_r2.calls.first[1][:key]
  end

  test "uploading parts and completing saves the recording" do
    recording = create_recording

    post upload_part_match_recording_path(@match, recording, part_number: 1),
      params: "hello",
      headers: { "CONTENT_TYPE" => "application/octet-stream" }

    assert_response :success
    assert_equal "\"etag-1\"", response.parsed_body["etag"]
    recording.reload
    assert_equal 5, recording.byte_size
    assert_equal [ { "part_number" => 1, "etag" => "\"etag-1\"", "size" => 5 } ], recording.parts
    assert_equal "hello", @fake_r2.uploaded_parts.last[:body]

    post complete_match_recording_path(@match, recording),
      params: { duration_seconds: 42 }, as: :json

    assert_response :success
    recording.reload
    assert recording.completed?
    assert_equal 42, recording.duration_seconds
    assert recording.completed_at.present?
    assert_equal playback_match_recording_path(@match, recording), response.parsed_body["playback_url"]

    complete_call = @fake_r2.calls.find { |call| call.first == :complete_multipart_upload }
    assert_equal [ { part_number: 1, etag: "\"etag-1\"" } ], complete_call[1][:multipart_upload][:parts]
  end

  test "aborting marks the recording as failed and aborts the multipart upload" do
    recording = create_recording

    post abort_match_recording_path(@match, recording), as: :json

    assert_response :success
    assert recording.reload.failed?
    assert @fake_r2.calls.any? { |call| call.first == :abort_multipart_upload }
  end

  test "match page shows completed recordings" do
    recording = create_recording(status: :completed, duration_seconds: 125, completed_at: Time.current)

    get match_path(@match)

    assert_response :success
    assert_select "[data-controller='recording-player']"
    assert_select "video:not([controls]) source[src='#{playback_match_recording_path(@match, recording)}']"
  end

  test "playback redirects to a presigned R2 URL" do
    recording = create_recording(status: :completed, completed_at: Time.current)

    with_r2_stub(:presigned_url, "https://r2.example.test/video.webm") do
      get playback_match_recording_path(@match, recording)
    end

    assert_redirected_to "https://r2.example.test/video.webm"
  end

  test "any signed-in user can start a recording, matching stream access" do
    sign_in @charlie

    post match_recordings_path(@match), params: { content_type: "video/webm" }, as: :json

    assert_response :created
    assert_equal 1, @match.recordings.count
  end

  test "guests cannot start recordings" do
    sign_out @alice

    post match_recordings_path(@match), params: { content_type: "video/webm" }, as: :json

    assert_response :unauthorized
    assert_equal 0, @match.recordings.count
  end

  test "recording start reports when R2 is not configured" do
    with_r2_stub(:configured?, false) do
      post match_recordings_path(@match), params: { content_type: "video/webm" }, as: :json
    end

    assert_response :service_unavailable
    assert_equal "Cloud recording is not configured", response.parsed_body["error"]
    assert_equal 0, @match.recordings.count
  end

  private

  def with_r2_stub(method_name, result)
    original = R2Storage.method(method_name)
    R2Storage.define_singleton_method(method_name) { |*| result }
    yield
  ensure
    R2Storage.define_singleton_method(method_name, original)
  end

  def create_recording(status: :recording, duration_seconds: nil, completed_at: nil)
    @match.recordings.create!(
      storage_key: Recording.build_storage_key(@match.id, "video/webm"),
      upload_id: "upload-123",
      content_type: "video/webm",
      started_at: Time.current,
      status: status,
      duration_seconds: duration_seconds,
      completed_at: completed_at
    )
  end
end
