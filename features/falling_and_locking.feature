Feature: Falling, timing and locking
  Pieces fall one row per gravity tick. A piece that cannot fall locks on the
  next tick, so it can still be moved until then. Soft drop shortens the tick
  to 50 ms; hard drop drops and locks at once.

  Scenario: At level 0 the piece falls one row every 800 ms
    Given the piece sequence is T
    And a new game has started
    When 799 ms pass
    Then the falling piece's top row is 0
    When 1 ms passes
    Then the falling piece's top row is 1
    When 800 ms pass
    Then the falling piece's top row is 2

  Scenario Outline: The gravity interval depends on the starting level
    Given the starting level is <level>
    And a new game has started
    Then the level is <level>
    And the gravity interval is <interval> ms
    When <just before> ms pass
    Then the falling piece's top row is 0
    When 1 ms passes
    Then the falling piece's top row is 1

    Examples:
      | level | interval | just before |
      | 0     | 800      | 799         |
      | 1     | 720      | 719         |
      | 2     | 630      | 629         |
      | 3     | 550      | 549         |
      | 4     | 470      | 469         |
      | 5     | 380      | 379         |
      | 6     | 300      | 299         |
      | 7     | 220      | 219         |
      | 8     | 130      | 129         |
      | 9     | 100      | 99          |

  Scenario Outline: Gravity at higher levels
    Given a new game has started
    And the player has cleared <lines> lines
    Then the level is <level>
    And the gravity interval is <interval> ms

    Examples:
      | lines | level | interval |
      | 100   | 10    | 80       |
      | 129   | 12    | 80       |
      | 130   | 13    | 70       |
      | 159   | 15    | 70       |
      | 160   | 16    | 50       |
      | 400   | 40    | 50       |

  Scenario: A resting piece locks on the next tick, not before
    Given the piece sequence is O, T
    And a new game has started
    And the piece is moved down until it rests on the stack
    When 799 ms pass
    Then the bottom rows are:
      """
      ....@@....
      ....@@....
      """
    When 1 ms passes
    Then the bottom rows are:
      """
      ....##....
      ....##....
      """
    And the falling piece is a T piece
    And the sound "lock" plays

  Scenario: A resting piece can be slid off a ledge before the next tick
    Given the piece sequence is O, T
    And a new game has started
    And the bottom rows of the board are:
      """
      ....##....
      """
    And the piece is moved down until it rests on the stack
    When 700 ms pass
    And the player presses Right 2 times
    And 100 ms pass
    Then the bottom rows are:
      """
      ..........
      ......@@..
      ....##@@..
      """
    When 800 ms pass
    Then the bottom rows are:
      """
      ..........
      ......##..
      ....####..
      """

  Scenario: Holding Down soft drops one row every 50 ms for 1 point a row
    Given the piece sequence is T
    And a new game has started
    When the player holds Down
    Then the gravity interval is 50 ms
    When 200 ms pass
    Then the falling piece's top row is 4
    And the score is 4
    When the player releases Down
    Then the gravity interval is 800 ms

  Scenario: A soft dropped piece locks on a failed tick
    Given the piece sequence is T, O
    And a new game has started
    When the player holds Down for 950 ms
    Then the bottom rows are:
      """
      ....#.....
      ...###....
      """
    And the score is 18
    And the falling piece is an O piece

  Scenario: Soft drop never slows the piece down
    Given a new game has started
    And the player has cleared 160 lines
    When the player holds Down
    Then the gravity interval is 50 ms

  Scenario: Hard drop drops the piece and locks it at once for 2 points a row
    Given the piece sequence is T, O
    And a new game has started
    When the player presses Space
    Then the bottom rows are:
      """
      ....#.....
      ...###....
      """
    And the score is 36
    And the falling piece is an O piece
    And the sound "lock" plays
