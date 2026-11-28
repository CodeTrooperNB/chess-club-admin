require "rails_helper"

RSpec.describe Match, "recorded from several threads", type: :model do
  # Threads need committed rows. A wrapping test transaction would hide them.
  self.use_transactional_tests = false

  after do
    clear_tables
  end

  it "leaves a contiguous board that replaying the match rows reproduces" do
    clear_tables

    club = Club.create!(name: "Concurrent")
    8.times do |index|
      club.members.create!(
        name: "P#{index}",
        surname: "Player",
        email: "p#{index}@concurrent.test",
        birthday: "1990-01-01"
      )
    end
    initial_order = club.ladder.pluck(:id)
    pairs = [
      [ 0, 1, nil ],
      [ 2, 3, 2 ],
      [ 4, 5, 5 ],
      [ 1, 6, 6 ],
      [ 0, 7, nil ],
      [ 3, 7, 3 ]
    ].map { |first, second, winner| [ initial_order[first], initial_order[second], winner && initial_order[winner] ] }

    ActiveRecord::Base.connection_pool.release_connection
    threads = start_together(pairs) do |first_id, second_id, winner_id|
      Match.record!(
        club: Club.find(club.id),
        first_member: Member.find(first_id),
        second_member: Member.find(second_id),
        winner: winner_id && Member.find(winner_id)
      )
    end
    threads.each(&:value)

    ranks = club.ladder.pluck(:rank)
    expect(ranks).to eq((1..initial_order.length).to_a)
    expect(Member.where(club: club).sum(:games_played)).to eq(2 * pairs.length)

    replayed = Match.where(club: club).order(:id).reduce(initial_order) do |order, match|
      Ranking::Board.new(order).apply(
        first_id: match.first_member_id,
        second_id: match.second_member_id,
        winner_id: match.winner_id
      )
    end
    expect(club.ladder.pluck(:id)).to eq(replayed)
  end

  # Sessions belong to a user, and users belong to a club, so both go before the club.
  def clear_tables
    Session.delete_all
    Match.delete_all
    MemberDataKey.delete_all
    Member.delete_all
    User.delete_all
    Club.delete_all
  end

  def start_together(work)
    gate = Mutex.new
    signal = ConditionVariable.new
    waiting = 0
    go = false

    work.map do |job|
      Thread.new do
        gate.synchronize do
          waiting += 1
          if waiting == work.length
            go = true
            signal.broadcast
          else
            signal.wait(gate) until go
          end
        end

        ActiveRecord::Base.connection_pool.with_connection do
          yield(*job)
        end
      end
    end
  end
end
