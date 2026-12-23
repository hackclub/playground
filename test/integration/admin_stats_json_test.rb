require "test_helper"

class AdminStatsJsonTest < ActionDispatch::IntegrationTest
  NOW = Time.utc(2026, 9, 30, 16)

  setup do
    travel_to NOW
    ProgramWindow.current = ProgramWindow.new(starts_at: Time.utc(2026, 9, 28, 13), ends_at: Time.utc(2026, 10, 10, 13))
  end

  test "an admin gets the queues, active people by day, and approved projects by day" do
    admin = log_in("admin")
    user = User.create!(hca_id: "ident!ann", email: "ann@example.com", display_name: "ann", verification_status: "verified", ysws_eligible: true)
    pet = user.projects.create!(name: "annpet", hackatime_projects: [ "annpet" ], tracked_seconds: 3600)
    pet.ships.create!(user:, claimed_seconds: 3600, created_at: Time.utc(2026, 9, 29, 2))
    done = pet.ships.create!(user:, claimed_seconds: 3600)
    done.update_columns(state: "approved", review_status: "approved", fraud_status: "passed", approved_seconds: 3600,
                        reviewed_at: Time.utc(2026, 9, 29, 8), fraud_reviewed_at: Time.utc(2026, 9, 30, 2), reviewer_id: admin.id)
    user.redemptions.create!(goal_key: "stickers", address: { "line_1" => "15 Falls Road" }, status: "pending")
    CodingHour.create!(user:, hour: Time.utc(2026, 9, 29, 15), seconds: 600)

    get admin_stats_path(format: :json)

    assert_response :success
    json = response.parsed_body
    assert_equal "playground", json["program"]
    assert_equal NOW.iso8601, json["generated_at"]
    assert_equal({ "count" => 1, "oldest_at" => Time.utc(2026, 9, 29, 2).iso8601 }, json["queues"]["review"])
    assert_equal({ "count" => 0, "oldest_at" => nil }, json["queues"]["fraud"])
    assert_equal 1, json["queues"]["fulfillment"]["count"]
    assert_not_nil json["queues"]["fulfillment"]["oldest_at"]
    days = json["daily_active_users"].index_by { it["date"] }
    assert_equal %w[2026-09-28 2026-09-29 2026-09-30], days.keys
    assert_equal 1, days["2026-09-29"]["count"]
    assert_equal 0, days["2026-09-30"]["count"]
    # Fraud passed at 22:00 Eastern on the 29th.
    assert_equal({ "total" => 1, "by_day" => [ { "date" => "2026-09-29", "count" => 1 } ] }, json["weighted_projects"])
  end

  test "someone who is not an admin gets a 404" do
    log_in("participant")
    get admin_stats_path(format: :json)
    assert_response :not_found
  end

  test "someone signed out gets a 404" do
    get admin_stats_path(format: :json)
    assert_response :not_found
  end
end
