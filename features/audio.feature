Feature: Music and sound effects
  Original chiptune music, synthesized in code from square and triangle
  waves: one theme for the menus and one for gameplay. Short sound effects
  play for game events.

  Scenario: The menu theme plays in the menus and the game theme during play
    Given the game is at the main menu
    Then the music playing is "menu_theme"
    When the player presses Enter
    Then the music playing is "game_theme"
    When the player presses Esc
    Then the music playing is "game_theme"
    When the player presses Q
    Then the music playing is "menu_theme"

  Scenario: Moving and rotating make sounds, bumping a wall does not
    Given the piece sequence is T
    And a new game has started
    When the player presses Left
    Then the sound "move" plays
    When the player presses X
    Then the sound "rotate" plays
    When the player presses Left 3 times
    And the player presses Left
    Then no sound plays

  Scenario: Music can be switched off in the options
    Given the game is at the main menu
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Enter
    Then no music is playing
    When the player presses Esc
    And the player presses Enter
    Then no music is playing

  Scenario: Music volume 0 is silent
    Given the game is at the main menu
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Down
    And the player presses Left 10 times
    Then the music volume is 0
    And no music is playing

  Scenario: Sound effects can be switched off in the options
    Given the game is at the main menu
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Down 2 times
    And the player presses Enter
    Then sound effects are off
    When the player presses Esc
    And the player presses Enter
    And the player presses Left
    Then no sound plays

  Scenario: Both themes are square and triangle chiptunes
    Given the game is running
    Then the tune "menu_theme" uses only square and triangle waves
    And the tune "game_theme" uses only square and triangle waves
    And the tune "menu_theme" makes sound without clipping
    And the tune "game_theme" makes sound without clipping

  Scenario: The sound effects are short and audible
    Given the game is running
    Then every sound effect makes sound without clipping
