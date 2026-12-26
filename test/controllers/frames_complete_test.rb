require "test_helper"

class FramesCompleteTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", password: "password")
    @bob   = User.create!(name: "Bob",   email: "bob@example.com",   password: "password")
    @match = Match.create!(
      player1: @alice, player2: @bob,
      scoring_mode: :granular, status: :in_progress, match_format: :standard
    )
    @frame = @match.frames.create!(frame_number: 1, status: :in_progress, first_to_break: @alice)
    @match.update!(current_frame: @frame)
    sign_in @alice
  end

  test "completing a frame redirects to the match without creating the next frame" do
    post complete_frame_path(@frame), params: { winner_id: @alice.id }

    assert_redirected_to match_path(@match)
    match = @match.reload
    assert match.in_progress?
    assert_nil match.current_frame
    assert_equal [ @frame ], match.frames.to_a
    assert @frame.reload.completed?
    assert_equal @alice, @frame.winner

    follow_redirect!
    assert_select "button", text: /Start next frame/
  end

  test "confirming a frame result redirects to the match without creating the next frame" do
    @frame.update!(pending_winner: @alice)

    post confirm_result_frame_path(@frame)

    assert_redirected_to match_path(@match)
    match = @match.reload
    assert match.in_progress?
    assert_nil match.current_frame
    assert_equal [ @frame ], match.frames.to_a
    assert @frame.reload.completed?
    assert_equal @alice, @frame.winner
  end

  test "completing the winning frame marks the match completed without creating another frame" do
    @match.update!(best_of: 3)
    @frame.update!(status: :completed, winner: @alice, completed_at: Time.current)
    next_frame = @match.frames.create!(frame_number: 2, status: :in_progress, first_to_break: @bob)
    @match.update!(current_frame: next_frame)

    post complete_frame_path(next_frame), params: { winner_id: @alice.id }

    assert_redirected_to match_path(@match)
    match = @match.reload
    assert match.completed?
    assert_nil match.current_frame
    assert_equal 2, match.frames.count
  end
end
