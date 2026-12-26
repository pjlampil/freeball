require "test_helper"

class FramesDestroyTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @admin = User.create!(name: "Admin", email: "admin@example.com", password: "password", superuser: true)
    @alice = User.create!(name: "Alice", email: "alice@example.com", password: "password")
    @bob   = User.create!(name: "Bob",   email: "bob@example.com",   password: "password")
  end

  def create_match(status: :in_progress, best_of: nil)
    Match.create!(
      player1: @alice, player2: @bob,
      scoring_mode: :granular, status: status, match_format: :standard, best_of: best_of
    )
  end

  test "superuser can delete a completed frame and its visits and shots" do
    match = create_match
    frame1 = match.frames.create!(frame_number: 1, status: :completed, winner: @alice, first_to_break: @alice)
    frame2 = match.frames.create!(frame_number: 2, status: :in_progress, first_to_break: @bob)
    match.update!(current_frame: frame2)
    visit = frame1.visits.create!(player: @alice, visit_number: 1)
    shot = visit.shots.create!(ball: :red, result: :potted, sequence: 1)

    sign_in @admin
    delete frame_path(frame1)

    assert_redirected_to match_path(match)
    refute Frame.exists?(frame1.id)
    refute Visit.exists?(visit.id)
    refute Shot.exists?(shot.id)
    assert_equal frame2, match.reload.current_frame
  end

  test "non-superuser cannot delete a frame" do
    match = create_match
    frame = match.frames.create!(frame_number: 1, status: :in_progress, first_to_break: @alice)
    match.update!(current_frame: frame)

    sign_in @alice
    delete frame_path(frame)

    assert_redirected_to root_path
    assert Frame.exists?(frame.id)
  end

  test "guest cannot delete a frame" do
    match = create_match
    frame = match.frames.create!(frame_number: 1, status: :in_progress, first_to_break: @alice)
    match.update!(current_frame: frame)

    delete frame_path(frame)

    assert_response :redirect
    assert Frame.exists?(frame.id)
  end

  test "deleting the current frame removes it without creating a replacement" do
    match = create_match(best_of: 3)
    frame1 = match.frames.create!(frame_number: 1, status: :completed, winner: @alice, first_to_break: @alice)
    frame2 = match.frames.create!(frame_number: 2, status: :in_progress, first_to_break: @bob)
    match.update!(current_frame: frame2)

    sign_in @admin
    delete frame_path(frame2)

    assert_redirected_to match_path(match)
    refute Frame.exists?(frame2.id)
    assert_equal [ frame1 ], match.reload.frames.to_a
    assert_nil match.current_frame
    assert match.in_progress?
  end

  test "deleting the only frame puts the match back to upcoming" do
    match = create_match
    frame = match.frames.create!(frame_number: 1, status: :in_progress, first_to_break: @alice)
    match.update!(current_frame: frame)

    sign_in @admin
    delete frame_path(frame)

    assert_redirected_to match_path(match)
    refute Frame.exists?(frame.id)
    match.reload
    assert match.upcoming?
    assert_nil match.current_frame
  end

  test "deleting a winning frame reopens a completed match" do
    match = create_match(status: :completed, best_of: 3)
    frame1 = match.frames.create!(frame_number: 1, status: :completed, winner: @alice, first_to_break: @alice)
    frame2 = match.frames.create!(frame_number: 2, status: :completed, winner: @alice, first_to_break: @bob)

    sign_in @admin
    delete frame_path(frame2)

    assert_redirected_to match_path(match)
    match.reload
    assert match.in_progress?
    assert_nil match.current_frame
    assert_equal [ frame1 ], match.frames.to_a
  end

  test "starting the next frame after deleting the current frame continues numbering" do
    match = create_match(best_of: 3)
    frame1 = match.frames.create!(frame_number: 1, status: :completed, winner: @alice, first_to_break: @alice)
    frame2 = match.frames.create!(frame_number: 2, status: :in_progress, first_to_break: @bob)
    match.update!(current_frame: frame2)

    sign_in @admin
    delete frame_path(frame2)
    post start_match_path(match)

    next_frame = match.reload.current_frame
    assert next_frame
    assert_equal 2, next_frame.frame_number
    assert_equal @bob, next_frame.first_to_break
    assert_equal 1, next_frame.visits.count
    assert_equal [ frame1, next_frame ], match.frames.order(:frame_number).to_a
  end
end
