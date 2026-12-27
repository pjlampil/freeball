require "test_helper"

class MatchesStreamOverlayTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @alice = User.create!(name: "Alice", email: "alice@example.com", password: "password")
    @bob   = User.create!(name: "Bob",   email: "bob@example.com",   password: "password")
    @match = Match.create!(
      player1: @alice, player2: @bob,
      scoring_mode: :granular, status: :in_progress, match_format: :standard
    )

    completed_frame = @match.frames.create!(
      frame_number: 1, status: :completed, first_to_break: @alice,
      winner: @alice, started_at: 1.hour.ago, completed_at: 30.minutes.ago
    )
    completed_frame.visits.create!(player: @alice, visit_number: 1)

    @frame = @match.frames.create!(frame_number: 2, status: :in_progress, first_to_break: @alice)
    @match.update!(current_frame: @frame)

    visit = @frame.visits.create!(player: @alice, visit_number: 1)
    visit.shots.create!(ball: :red, result: :potted, sequence: 1)
    visit.shots.create!(ball: :black, result: :potted, sequence: 2)
  end

  test "watch page overlays frames, points, and the active break on the video" do
    get watch_match_path(@match)

    assert_response :success
    assert_select "#stream-video-wrap #stream-overlay-content" do
      assert_select "[data-overlay-frames='#{@alice.id}']", text: "1"
      assert_select "[data-overlay-player='#{@alice.id}'] [data-overlay-points]", text: "8"
      assert_select "[data-overlay-break][data-overlay-break-player='#{@alice.id}'][data-overlay-animation-duration-ms='4500']",
                    text: "Break 8"

      assert_select "[data-overlay-frames='#{@bob.id}']", text: "0"
      assert_select "[data-overlay-player='#{@bob.id}'] [data-overlay-points]", text: "0"
    end
    assert_select "[data-overlay-event][data-overlay-event-type='pot'][data-overlay-event-side='left'].left-0" do
      assert_select "[data-overlay-event-pill]", text: /Pots Black/
      assert_select "[data-overlay-event-pill]", text: /\+7/
    end
  end

  test "overlay event aligns to the right edge for player 2" do
    bob_visit = @frame.visits.create!(player: @bob, visit_number: 2)
    bob_visit.shots.create!(ball: :pink, result: :potted, sequence: 1)
    @frame.visits.first.shots.update_all(created_at: 1.minute.ago, updated_at: 1.minute.ago)

    get watch_match_path(@match)

    assert_response :success
    assert_select "[data-overlay-event][data-overlay-event-type='pot'][data-overlay-event-side='right'].right-0" do
      assert_select "[data-overlay-event-pill]", text: /Pots Pink/
      assert_select "[data-overlay-event-pill]", text: /\+6/
    end
  end

  test "overlay shows a foul animation with the foul value and opponent" do
    visit = @frame.visits.first
    visit.shots.create!(ball: :red, result: :foul, foul_value: 4, sequence: 3)

    get watch_match_path(@match)

    assert_response :success
    assert_select "[data-overlay-event][data-overlay-event-type='foul']" do
      assert_select "[data-overlay-event-pill]", text: /Foul/
      assert_select "[data-overlay-event-pill]", text: /4 to Bob/
    end
  end

  test "overlay shows a miss animation when a visit ends without a shot" do
    visit = @frame.visits.first
    visit.update!(ended_by: :miss, updated_at: 1.second.from_now)
    @frame.visits.create!(player: @bob, visit_number: 2)

    get watch_match_path(@match)

    assert_response :success
    assert_select "[data-overlay-event][data-overlay-event-type='miss'] [data-overlay-event-pill]",
                  text: /Miss/
  end

  test "overlay event disappears once it is old" do
    @frame.visits.first.shots.update_all(created_at: 5.seconds.ago, updated_at: 5.seconds.ago)

    get watch_match_path(@match)

    assert_response :success
    assert_select "[data-overlay-event]", count: 0
    assert_select "[data-overlay-break]", count: 0
  end

  test "break badge stays visible longer than the action event" do
    @frame.visits.first.shots.update_all(created_at: 3.5.seconds.ago, updated_at: 3.5.seconds.ago)

    get watch_match_path(@match)

    assert_response :success
    assert_select "[data-overlay-event]", count: 0
    assert_select "[data-overlay-break]", text: "Break 8"
  end

  test "stream preview includes the same score overlay" do
    sign_in @alice

    get stream_match_path(@match)

    assert_response :success
    assert_select "#preview + #stream-overlay #stream-overlay-content" do
      assert_select "[data-overlay-player='#{@alice.id}'] [data-overlay-points]", text: "8"
      assert_select "[data-overlay-break]", text: "Break 8"
      assert_select "[data-overlay-event][data-overlay-event-type='pot']"
    end
    assert_select "input#record-to-cloud[type='checkbox']:not([checked]):not([disabled])"
  end

  test "overlay does not show a break badge for an empty active visit" do
    @frame.visits.destroy_all
    @frame.visits.create!(player: @bob, visit_number: 1)

    get watch_match_path(@match)

    assert_response :success
    assert_select "#stream-overlay-content [data-overlay-break]", count: 0
  end
end
