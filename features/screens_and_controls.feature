Feature: Screens, menus and controls
  Menus use Up / Down to choose, Enter to select and Esc to go back.
  Esc or P pauses and resumes; while paused, Q quits to the main menu.

  Scenario: The game opens at the main menu
    Given the game is running
    Then the screen is "main menu"
    And the screen shows "START"
    And the screen shows "HIGH SCORES"
    And the screen shows "OPTIONS"
    And the screen shows "EXIT"
    And the selected menu item is "START"

  Scenario: Choosing menu items with Up and Down
    Given the game is at the main menu
    When the player presses Down
    Then the selected menu item is "HIGH SCORES"
    When the player presses Down 2 times
    Then the selected menu item is "EXIT"
    When the player presses Up
    Then the selected menu item is "OPTIONS"

  Scenario: Starting a game
    Given the game is at the main menu
    When the player presses Enter
    Then the screen is "playing"
    And the play area is shown
    And the next piece is shown beside the play area
    And the screen shows "SCORE"
    And the screen shows "LEVEL"
    And the screen shows "LINES"
    And the score is 0
    And the level is 0
    And the lines cleared count is 0

  Scenario: Exiting from the main menu
    Given the game is at the main menu
    When the player presses Up
    Then the selected menu item is "EXIT"
    When the player presses Enter
    Then the game has exited

  Scenario: Opening the high scores from the main menu
    Given the game is at the main menu
    When the player presses Down
    And the player presses Enter
    Then the screen is "high scores"
    When the player presses Esc
    Then the screen is "main menu"

  Scenario Outline: Pausing hides the play area and stops time
    Given the piece sequence is T
    And a new game has started
    When the player presses <key>
    Then the screen is "paused"
    And the screen shows "PAUSED"
    And the play area is hidden
    And the next piece is hidden
    And the screen shows "SCORE"
    When 5000 ms pass
    And the player presses Left
    Then the screen is "paused"
    When the player presses <key>
    Then the screen is "playing"
    And the play area is shown
    And the falling piece's top row is 0
    And the falling piece covers columns 3-5

    Examples:
      | key |
      | Esc |
      | P   |

  Scenario: Quitting to the main menu while paused
    Given a new game has started
    When the player presses Q
    Then the screen is "playing"
    When the player presses P
    And the player presses Q
    Then the screen is "main menu"

  Scenario: Options can be changed and are used by the next game
    Given the game is at the main menu
    When the player presses Down 2 times
    And the player presses Enter
    Then the screen is "options"
    And the screen shows "MUSIC: ON"
    And the screen shows "MUSIC VOLUME: 7"
    And the screen shows "SOUND EFFECTS: ON"
    And the screen shows "STARTING LEVEL: 0"
    When the player presses Enter
    Then music is off
    When the player presses Down
    And the player presses Left 2 times
    Then the music volume is 5
    When the player presses Down
    And the player presses Right
    Then sound effects are off
    When the player presses Down
    And the player presses Right 5 times
    Then the screen shows "STARTING LEVEL: 5"
    When the player presses Esc
    Then the screen is "main menu"
    When the player presses Enter
    Then the level is 5
    And the gravity interval is 380 ms

  Scenario: Option values stay within their ranges
    Given the game is at the main menu
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Down 3 times
    And the player presses Left
    Then the screen shows "STARTING LEVEL: 0"
    When the player presses Right 20 times
    Then the screen shows "STARTING LEVEL: 9"
    When the player presses Up 2 times
    And the player presses Right 10 times
    Then the music volume is 10

  Scenario: Back leaves the options menu
    Given the game is at the main menu
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Up
    Then the selected menu item is "BACK"
    When the player presses Enter
    Then the screen is "main menu"
