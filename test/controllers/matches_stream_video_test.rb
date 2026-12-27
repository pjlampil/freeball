require "test_helper"

class MatchesStreamVideoTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", password: "password")
    @bob   = User.create!(name: "Bob", email: "bob@example.com", password: "password")
    @match = Match.create!(
      player1: @alice, player2: @bob,
      scoring_mode: :granular, status: :in_progress, match_format: :standard
    )
  end

  test "viewer's remote video starts muted so the browser doesn't block autoplay" do
    get watch_match_path(@match)

    assert_response :success
    assert_select "#stream-video-wrap video#stream-video[autoplay][muted][playsinline]"
  end

  test "watch page offers a way to unmute the stream" do
    get watch_match_path(@match)

    assert_response :success
    assert_select "#stream-video-wrap button#stream-unmute-btn"
  end

  test "streamer's own preview also stays muted to avoid feedback" do
    sign_in @alice

    get stream_match_path(@match)

    assert_response :success
    assert_select "video#preview[autoplay][muted][playsinline]"
  end
end
