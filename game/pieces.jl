# Block Game: the board and the pieces.

@board width = 10 height = 20

# Each piece is drawn in its starting rotation, inside its rotation box.
# Pieces start with their blocks touching the top row, centred.

@piece I "#4cc9f0" """
    ....
    ####
    ....
    ....
"""

@piece O "#ffd23f" """
    ##
    ##
"""

@piece T "#b388eb" """
    .#.
    ###
    ...
"""

@piece S "#5fd068" """
    .##
    ##.
    ...
"""

@piece Z "#ef476f" """
    ##.
    .##
    ...
"""

@piece J "#3a86ff" """
    #..
    ###
    ...
"""

@piece L "#ff9f1c" """
    ..#
    ###
    ...
"""

# Every 7 pieces in a row contain each shape exactly once.
@randomizer bag

# If a rotated piece does not fit, try shifting it by these columns, in order.
@kicks 0 -1 +1 -2 +2
