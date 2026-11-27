require "rails_helper"

RSpec.describe Ranking::Board do
  def board_from_10(*from_10)
    (1..9).to_a + from_10
  end

  def apply(first_id:, second_id:, winner_id:)
    start = (1..16).to_a
    result = Ranking::Board.new(start).apply(first_id:, second_id:, winner_id:)
    expect(start).to eq((1..16).to_a)
    result
  end

  it "leaves a 10 vs 11 draw unchanged" do
    expect(apply(first_id: 10, second_id: 11, winner_id: nil)).to eq((1..16).to_a)
  end

  it "moves 13 to 12 on a 10 vs 13 draw and leaves the favourite in place" do
    expect(apply(first_id: 10, second_id: 13, winner_id: nil)).to eq(
      board_from_10(10, 11, 13, 12, 14, 15, 16)
    )
  end

  it "moves the underdog up one on a gap of 2 draw" do
    expect(apply(first_id: 10, second_id: 12, winner_id: nil)).to eq(
      board_from_10(10, 12, 11, 13, 14, 15, 16)
    )
  end

  it "swaps a 10 vs 11 underdog win" do
    expect(apply(first_id: 10, second_id: 11, winner_id: 11)).to eq(
      board_from_10(11, 10, 12, 13, 14, 15, 16)
    )
  end

  it "jumps a 10 vs 12 underdog win into the favourite's seat" do
    expect(apply(first_id: 10, second_id: 12, winner_id: 12)).to eq(
      board_from_10(12, 10, 11, 13, 14, 15, 16)
    )
  end

  it "jumps a 10 vs 14 underdog win into the favourite's seat" do
    expect(apply(first_id: 10, second_id: 14, winner_id: 14)).to eq(
      board_from_10(14, 10, 11, 12, 13, 15, 16)
    )
  end

  it "finishes a 10 vs 15 underdog win with the favourite at 11 and the underdog at 13" do
    expect(apply(first_id: 10, second_id: 15, winner_id: 15)).to eq(
      board_from_10(11, 10, 12, 15, 13, 14, 16)
    )
  end

  it "finishes a 10 vs 16 underdog win with the favourite at 11 and the underdog at 13" do
    expect(apply(first_id: 10, second_id: 16, winner_id: 16)).to eq(
      board_from_10(11, 10, 12, 16, 13, 14, 15)
    )
  end

  it "uses the same board when the underdog is named first" do
    expect(apply(first_id: 16, second_id: 10, winner_id: 16)).to eq(
      board_from_10(11, 10, 12, 16, 13, 14, 15)
    )
  end

  it "leaves a favourite win unchanged" do
    expect(apply(first_id: 16, second_id: 10, winner_id: 10)).to eq((1..16).to_a)
  end

  it "rejects a winner who is not one of the two players" do
    expect {
      Ranking::Board.new((1..16).to_a).apply(first_id: 10, second_id: 16, winner_id: 12)
    }.to raise_error(ArgumentError, "winner must be one of the two players")
  end

  it "rejects a member playing themselves" do
    expect {
      Ranking::Board.new((1..16).to_a).apply(first_id: 10, second_id: 10, winner_id: nil)
    }.to raise_error(ArgumentError, "a member cannot play themselves")
  end
end
