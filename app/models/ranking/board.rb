module Ranking
  # The ladder rules as a list of ids, with no database.
  # Pass ids with rank 1 first. A nil winner_id is a draw. apply returns the next order and leaves the input alone.
  class Board
    def initialize(order)
      @order = order.dup.freeze
    end

    def apply(first_id:, second_id:, winner_id:)
      order = @order.dup
      favourite_index, underdog_index = indexes(order, first_id, second_id)
      favourite_id = order[favourite_index]
      underdog_id = order[underdog_index]
      gap = underdog_index - favourite_index

      if winner_id.nil?
        draw(order, underdog_id, gap)
      elsif winner_id == favourite_id
        order
      elsif winner_id == underdog_id
        underdog_win(order, favourite_id, underdog_id, favourite_index, gap)
      else
        raise ArgumentError, "winner must be one of the two players"
      end
    end

    private
      def indexes(order, first_id, second_id)
        raise ArgumentError, "a member cannot play themselves" if first_id == second_id

        first_index = order.index(first_id)
        second_index = order.index(second_id)
        if first_index.nil? || second_index.nil?
          raise ArgumentError, "both players must be on the board"
        end

        [ first_index, second_index ].minmax
      end

      def draw(order, underdog_id, gap)
        return order if gap == 1

        swap_with_previous(order, underdog_id)
        order
      end

      def underdog_win(order, favourite_id, underdog_id, favourite_index, gap)
        if gap <= 4
          insert_at(order, underdog_id, favourite_index)
        else
          swap_with_next(order, favourite_id)
          move_up(order, underdog_id, gap / 2)
        end

        order
      end

      def swap_with_previous(order, id)
        index = order.index(id)
        raise ArgumentError, "nobody is above this player" if index.nil? || index.zero?

        order[index - 1], order[index] = order[index], order[index - 1]
      end

      def swap_with_next(order, id)
        index = order.index(id)
        raise ArgumentError, "nobody is below this player" if index.nil? || index >= order.length - 1

        order[index], order[index + 1] = order[index + 1], order[index]
      end

      def insert_at(order, id, index)
        current = order.index(id)
        order.delete_at(current)
        index -= 1 if current < index
        order.insert(index, id)
      end

      def move_up(order, id, places)
        from = order.index(id)
        to = from - places
        raise ArgumentError, "move is off the board" if to.negative?

        order.insert(to, order.delete_at(from))
      end
  end
end
