# The numbers the external stats page reads, from GET /admin/stats.json. It
# only reshapes what the admin stats page already works out (ProgramStats)
# and the queue scopes, so the two never disagree.
class StatsJson
  def initialize(stats, now: stats.now)
    @stats = stats
    @now = now
  end

  def as_json(*)
    {
      program: "playground", generated_at: @now.iso8601,
      queues: { review: waiting(@stats.review.review_queue), fraud: waiting(@stats.review.fraud_queue), fulfillment: fulfillment },
      daily_active_users: daily_active_users,
      weighted_projects: weighted_projects
    }
  end

  private

  def waiting(queue) = { count: queue.count, oldest_at: queue.oldest&.iso8601 }

  def fulfillment
    count, oldest = Redemption.to_fulfill.unscope(:order).pick(Arel.star.count, Redemption.arel_table[:created_at].minimum)
    { count:, oldest_at: oldest&.iso8601 }
  end

  # Everyone active on each Eastern day of the window so far: people here
  # with Hackatime time plus the side guides' people, as the page's bars
  # count them. Each side guide's share is a key of its own.
  def daily_active_users
    @stats.active_days.map do |day|
      { date: day.date.iso8601, count: day.total, **day.readers.transform_keys(&:to_sym) }
    end
  end

  # This app has no weighting of projects: a ship is approved or it is not,
  # and what review adjusts is its hours (approved_seconds), not its worth as
  # a project. So a weighted project is one approved ship, counted on the
  # Eastern day its last check (fraud, else review) passed.
  def weighted_projects
    zone = ActiveSupport::TimeZone[ProgramWindow::ZONE]
    ships = Ship.arel_table
    times = Ship.where(state: "approved").pluck(Arel::Nodes::NamedFunction.new("COALESCE", [ ships[:fraud_reviewed_at], ships[:reviewed_at], ships[:updated_at] ]))
    by_day = times.map { it.in_time_zone(zone).to_date }.tally.sort.map { |date, count| { date: date.iso8601, count: } }
    { total: times.size, by_day: }
  end
end
