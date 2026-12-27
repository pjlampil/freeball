module StreamOverlayHelper
  OVERLAY_EVENT_DURATION_MS = 2800
  OVERLAY_BREAK_DURATION_MS = 4500

  # Returns the active break if it was updated recently enough to show over the score bug.
  def overlay_break_details(frame)
    return nil unless frame&.in_progress?

    visit = frame.current_visit
    return nil unless visit&.active?

    last_pot = visit.shots.where(result: :potted).order(:sequence).last
    return nil unless last_pot

    age_ms = ((Time.current - last_pot.created_at) * 1000).round
    return nil if age_ms >= OVERLAY_BREAK_DURATION_MS

    {
      id: "break-#{last_pot.id}",
      score: visit.break_score,
      age_ms: [ age_ms, 0 ].max,
      duration_ms: OVERLAY_BREAK_DURATION_MS
    }
  end

  # Returns the latest match action if it is recent enough to animate over the score bug.
  def overlay_event_details(frame, match)
    return nil unless frame

    event = latest_overlay_event(frame, match)
    return nil unless event

    age_ms = ((Time.current - event[:time]) * 1000).round
    return nil if age_ms >= OVERLAY_EVENT_DURATION_MS

    event.except(:time).merge(
      age_ms: [ age_ms, 0 ].max,
      duration_ms: OVERLAY_EVENT_DURATION_MS
    )
  end

  private

  def latest_overlay_event(frame, match)
    last_shot = frame.last_shot
    ended_visit = frame.visits.where(ended_by: [ :miss, :conceded ]).order(updated_at: :desc).first

    if ended_visit && (last_shot.nil? || ended_visit.updated_at > last_shot.created_at)
      player = ended_visit.player
      return {
        id: "visit-#{ended_visit.id}-#{ended_visit.ended_by}",
        type: ended_visit.ended_by,
        time: ended_visit.updated_at,
        player_name: player.name,
        player_id: player.id,
        side: player.id == match.player1_id ? "left" : "right",
        message: ended_visit.ended_by_miss? ? "Miss" : "Concedes",
        ball: nil,
        ball_label: nil,
        points: nil,
        foul_value: nil,
        opponent_name: nil
      }
    end

    return nil unless last_shot

    visit = last_shot.visit
    player = visit.player

    if last_shot.foul?
      opponent = match.player1 == player ? match.player2 : match.player1
      {
        id: "shot-#{last_shot.id}",
        type: "foul",
        time: last_shot.created_at,
        player_name: player.name,
        player_id: player.id,
        side: player.id == match.player1_id ? "left" : "right",
        message: "Foul",
        ball: nil,
        ball_label: nil,
        points: nil,
        foul_value: last_shot.foul_value,
        opponent_name: opponent.name
      }
    else
      ball = last_shot.ball
      ball_label = ball == "free_ball" ? "free ball" : ball.capitalize
      {
        id: "shot-#{last_shot.id}",
        type: "pot",
        time: last_shot.created_at,
        player_name: player.name,
        player_id: player.id,
        side: player.id == match.player1_id ? "left" : "right",
        message: "Pots #{ball_label}",
        ball: ball,
        ball_label: ball_label,
        points: last_shot.points,
        foul_value: nil,
        opponent_name: nil
      }
    end
  end
end
