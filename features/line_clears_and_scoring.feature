Feature: Line clears, scoring and levels
  Full rows are cleared when a piece locks and the rows above move down.
  Lines score 100 / 300 / 500 / 800 for 1-4 lines, times (level + 1), using
  the level before the clear. Level = starting level + lines cleared / 10.

  Scenario: A full row is cleared and the rows above move down
    Given the piece sequence is I, O
    And a new game has started
    And the bottom rows of the board are:
      """
      #.........
      ###....###
      """
    When the player presses Space
    Then the bottom rows are:
      """
      ..........
      #.........
      """
    And the lines cleared count is 1
    And the score is 138
    And the sound "line_clear" plays
    And the sound "lock" does not play

  Scenario Outline: Points for clearing lines
    Given the starting level is <level>
    And a new game has started
    And the bottom <lines> rows are full except column 0
    And an I piece is falling upright in column 0
    When the piece falls until it locks
    Then the lines cleared count is <lines>
    And the score is <points>

    Examples:
      | lines | level | points |
      | 1     | 0     | 100    |
      | 2     | 0     | 300    |
      | 3     | 0     | 500    |
      | 4     | 0     | 800    |
      | 1     | 1     | 200    |
      | 4     | 2     | 2400   |
      | 2     | 9     | 3000   |

  Scenario: Clearing 4 lines at once has its own sound
    Given a new game has started
    And the bottom 4 rows are full except column 0
    And an I piece is falling upright in column 0
    When the piece falls until it locks
    Then the sound "quad_clear" plays
    And the sound "line_clear" does not play

  Scenario: The clear that reaches a new level scores at the old level
    Given a new game has started
    And the player has cleared 9 lines
    And the bottom 2 rows are full except column 0
    And an I piece is falling upright in column 0
    When the piece falls until it locks
    Then the score is 300
    And the lines cleared count is 11
    And the level is 1
    And the sound "level_up" plays
    And the gravity interval is 720 ms

  Scenario: The level counts up from the starting level
    Given the starting level is 3
    And a new game has started
    And the player has cleared 18 lines
    And the bottom 2 rows are full except column 0
    And an I piece is falling upright in column 0
    When the piece falls until it locks
    Then the score is 1500
    And the lines cleared count is 20
    And the level is 5

  Scenario: Score points add up
    Given a new game has started
    And the player has 1000 points
    And the bottom 1 rows are full except column 0
    And an I piece is falling upright in column 0
    When the piece falls until it locks
    Then the score is 1100
