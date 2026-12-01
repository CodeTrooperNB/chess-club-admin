# Once a night, checks every club's ladder.
# A broken ladder is logged and the check fails, so the failed run is kept. Nobody is moved.
class LadderIntegrityCheckJob < ApplicationJob
  def perform
    failures = []

    Club.find_each do |club|
      club.audit_ladder!
    rescue Club::BrokenLadder => error
      Rails.logger.error("Ladder check failed for #{club.name}: #{error.message}")
      failures << error
    end

    return if failures.empty?
    raise failures.first if failures.one?

    raise Club::BrokenLadder, failures.map(&:message).join(" ")
  end
end
