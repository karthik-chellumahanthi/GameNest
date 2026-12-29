class GameGuide {
  const GameGuide(this.goal, this.steps, [this.examples = const []]);
  final String goal;
  final List<(String, String)> steps;
  final List<BoardExample> examples;
}

class BoardExample {
  const BoardExample(this.title, this.rows, this.caption);
  final String title, caption;
  final List<List<String>> rows;
}

const gameGuides = <String, GameGuide>{
  'bubble_blast': GameGuide(
    'Clear all attached bubbles before they touch the dashed danger line.',
    [('Choose a mode', 'Classic has 30 levels. In Endless, clearing a wave brings in a fresh formation and keeps your score. Keep going to beat your best.'),
     ('Aim and release', 'Drag to aim. Bounce shots off either wall. The small bubble beside the launcher is next.'),
     ('Pop and drop', 'Join three matching bubbles to pop them. Groups left hanging fall for extra points.'),
     ('Watch the line', 'Every shot lowers the board. Once per attempt, watch an ad or spend five coins to clear two rows of breathing room.')],
    [BoardExample('Bank shot', [['', '🟡', ''], ['', '↖', '│'], ['', '↗', '│']], 'Bounce off the wall to reach around a cluster.'),
     BoardExample('Cut the support', [['🔴', '🔴', '🔴'], ['', '🟡', ''], ['', '🔵', '']], 'Pop the red connection and both hanging bubbles drop.'),
     BoardExample('Danger line', [['', '🔵', ''], ['', '↓', ''], ['━', '━', '━']], 'An attached bubble touching the line ends the attempt.')],
  ),
  'memory': GameGuide(
    'Find more matching emoji pairs than your opponent on the sixteen-card board.',
    [
      (
        'Turn over two cards',
        'Tap one face-down card, remember its picture and position, then tap a different card. Two identical pictures stay face up and earn you one point. Take another turn after a match.',
      ),
      (
        'Remember a miss',
        'Two different pictures turn face down and the other player takes over. Remember both locations. If you later see one of those pictures somewhere else, you already know its partner.',
      ),
      (
        'Finish the board',
        'Choose a friend for pass-and-play or a bot and difficulty for solo play. Once all eight pairs are claimed, compare scores. Four pairs each is a tie.',
      ),
    ],
  ),
  'tictactoe': GameGuide(
    'Make an unbroken line of three of your marks on the 3 × 3 board.',
    [
      (
        'Place your mark',
        'X opens. Tap one empty square to claim it. O takes the next turn, either on the same phone or as the computer. A placed mark stays there for this round.',
      ),
      (
        'Check three directions',
        'Three across, three down or three on a corner-to-corner diagonal win immediately. If your opponent has two in a line and the third square is open, take that square unless you can win now.',
      ),
      (
        'Plan a second threat',
        'The center belongs to four possible lines. A corner belongs to three. Try to make two winning threats with one move. If the board fills before anyone makes a line, the round is a draw.',
      ),
    ],
    [
      BoardExample(
        'Block the diagonal',
        [
          ['X', 'O', '·'],
          ['·', 'X', '·'],
          ['O', '·', '·'],
        ],
        'O to move. Put O in the bottom-right square to block X from completing the diagonal.',
      ),
    ],
  ),
  'sudoku': GameGuide(
    'Fill every empty cell with a digit from 1 to 9. Each row, column and outlined 3 × 3 box must contain every digit exactly once.',
    [
      (
        'Enter a digit',
        'Choose Easy, Medium, Hard or Extreme to open your saved level. Tap an empty square, then a number on the keypad. You can also select the number first. Black clues and correct blue answers are locked. You can still tap them to highlight matching digits. Replace a red mistake or tap backspace to erase it.',
      ),
      (
        'Read the keypad',
        'The small number below each digit shows how many more times you need to place it on the board. Only clues, correct answers and hints count. A key turns gray and stops accepting input once all nine copies are in place.',
      ),
      (
        'Mark a possible digit',
        'Turn on Mark, select an empty square and tap any possible digits. Small blue marks sit in three rows, with 1–3 at the top, 4–6 in the middle and 7–9 at the bottom. Tap a digit again to remove it or use backspace to clear all marks in that square. Turn off Mark to enter an answer.',
      ),
      (
        'Check your marks',
        'If you try to mark a digit already confirmed in the same row, column or 3 × 3 box, the conflicting numbers flash light red and the mark is skipped. Marks cost no hearts. A correct answer or hint removes that digit from nearby marks in the same row, column and box. A wrong answer leaves the marks intact. Erase it to see the marks underneath.',
      ),
      (
        'Narrow the choices',
        'Tap a square to shade its row and column. Selecting a number or a single pencil mark also highlights every square containing that digit, including squares with several marks. Tap the same square again to clear the highlights. Use the row, column and 3 × 3 box to rule out digits for an empty square.',
      ),
      (
        'Solve an Extreme puzzle',
        'Extreme starts with 22 to 24 clues. When no single digit stands out, look for pairs or triples that reserve a set of digits for specific cells. The example below shows how a pair can reveal another answer. Every level has a logical solution.',
      ),
      (
        'Use hearts and hints',
        'A wrong entry costs one of three hearts. To get a hint, watch an ad or spend 5 coins, then tap an empty square or a red mistake. The correct answer is locked in. This does not restore a lost heart. Finish the board to unlock the next level in that difficulty. Retry replays this puzzle. After the last heart you can continue once with one heart, keeping your entries, timer and mistakes.',
      ),
      (
        'Resume a puzzle',
        'Each difficulty saves one unfinished puzzle on this device. Choose that difficulty again to resume with the same entries, marks, hearts, mistakes and time. Restart clears the current attempt.',
      ),
    ],
    [
      BoardExample(
        'One missing digit',
        [
          ['5', '3', '4'],
          ['6', '·', '2'],
          ['1', '9', '8'],
        ],
        'This 3 × 3 box already contains every digit except 7. Its center must be 7.',
      ),
      BoardExample(
        'Extreme • Spot a pair',
        [
          ['2,7', '2,7,9', '2,7'],
        ],
        'These are the possible digits for three empty cells in one row. The two outer cells must take 2 and 7 in some order. That leaves only 9 for the middle cell.',
      ),
    ],
  ),
  'fruit_merge': GameGuide(
    'Build larger fruit by dropping matching pairs together while keeping the pile below the warning line.',
    [
      (
        'Aim and drop',
        'Tap a horizontal position to drop there, or drag to adjust your aim and release. The fruit falls, rolls and settles against the pile. Check Next before choosing which side to build up.',
      ),
      (
        'Set up a chain',
        'Only two fruits of the same kind merge on contact. Two blueberries make a cherry. If that new cherry touches another cherry, they can immediately make an apricot. Leave room beside matching fruit so they can roll together.',
      ),
      (
        'Manage the height',
        'The sequence is blueberry, cherry, apricot, plum, pear, peach, pomegranate, pineapple and jackfruit. Two jackfruits disappear when they merge. Watch the crate-full countdown near the top. A pile that stays too high ends the round. After overflow, Watch ad to continue clears the fruit in the pile that crosses the warning line once per run. Keep your score and aim your next drop when ready.',
      ),
    ],
    [
      BoardExample(
        'A two-stage chain',
        [
          ['🫐', '🫐', '🍒'],
        ],
        'The blueberries merge into a cherry. If it rolls into the existing cherry, the pair makes an apricot.',
      ),
    ],
  ),
  'chess': GameGuide(
    'Checkmate the opposing king. The king is in checkmate when it is attacked and its player has no legal way to escape.',
    [
      (
        'Take a turn',
        'White moves first. Tap one of your pieces to see legal destinations, then tap a marked square. Move onto an opposing piece to capture it. Choose a friend or a computer opponent. Against the computer you can choose your side.',
      ),
      (
        'Choose a bot',
        'Easy gives beginners room to experiment. Medium looks for your immediate reply. Hard calculates combinations and plans endgames. Extreme searches deeper and may think for a few seconds. All four bots play offline.',
      ),
      (
        'Resume a match',
        'Tap Resume Game to choose a match saved on this device. You can also select the same mode, difficulty and side, then tap Continue Match. Use Restart on the board to start over.',
      ),
      (
        'Learn the pieces',
        'Rooks move along rows and columns. Bishops move diagonally. Queens combine those moves. Knights jump two squares in one direction and one sideways, even over other pieces. Kings move one square. Sliding pieces need a clear path.',
      ),
      (
        'Move a pawn',
        'A pawn advances one empty square toward the far edge, or two from its starting square if both are clear. It captures one square diagonally forward. Reach the last row to select a promotion piece.',
      ),
      (
        'Protect your king',
        'Answer check by moving the king, blocking the attack or capturing the attacker. The king may never move into attack. A player with no legal move whose king is safe draws by stalemate.',
      ),
      (
        'Special moves',
        'To castle, select the king and its legal two-square destination. The king and rook must be unmoved, the path clear, and the king safe at the start, in transit and at the end. En passant lets a pawn capture a neighbouring enemy pawn immediately after its two-square advance by moving diagonally to the square it passed.',
      ),
      (
        'Get help against the bot',
        'On your turn, tap Hint to highlight a suggested move. Extreme uses its deeper search for hints too. After a loss or draw, you can rewind two moves from each side once per match. Each reward requires an internet connection and your choice of watching an ad or spending 5 coins.',
      ),
    ],
    [
      BoardExample(
        'A knight near the center',
        [
          ['·', '×', '·', '×', '·'],
          ['×', '·', '·', '·', '×'],
          ['·', '·', '♞', '·', '·'],
          ['×', '·', '·', '·', '×'],
          ['·', '×', '·', '×', '·'],
        ],
        'Each × is one knight move away. The knight jumps over intervening pieces. A friendly piece on a destination prevents that landing.',
      ),
    ],
  ),
  'emoji_pop': GameGuide(
    'Catch falling emojis before they pass the bottom of the screen and try to beat the record for your difficulty.',
    [
      (
        'Catch by tapping',
        'Choose Normal, Hard or Extreme and start. Tap the emoji itself as it falls. Some sway sideways. When several are falling together, catch the lowest safe one first.',
      ),
      (
        'Choose your targets',
        'Regular catches score points. A star doubles subsequent catch points for five seconds. Ice slows the falling emojis for three seconds. A heart restores a life up to the maximum of three.',
      ),
      (
        'Survive the wave',
        'Let bombs fall past. Tapping one ends the round immediately. Missing a catchable emoji costs a life and breaks your streak. As the round speeds up, leave space around bombs when tapping nearby targets. After a bomb or your last missed catch, Watch ad to continue gives you one life and a clear field once per round. Tap Resume when ready.',
      ),
    ],
  ),
  'ludo': GameGuide(
    'Race all four coins from your starting yard along the track, through your coloured home lane and into the center.',
    [
      (
        'Roll and choose',
        'Set up human or computer players. On your turn tap the die and let it settle. Your playable coins appear on top of any stacks. Tap anywhere in a highlighted square to move one coin. With a six, you can bring a coin out of the yard or move one already on the track.',
      ),
      (
        'Move safely',
        'The whole roll goes to one coin. Landing on a lone opponent on an unsafe track square sends it back to its yard. Start and star squares protect coins. A roll with no legal move passes the turn.',
      ),
      (
        'Reach home exactly',
        'In your colour’s final lane, count the spaces to the center. A coin three steps away can finish on a three. A four must go to another eligible coin. A six or reaching home normally grants another roll. A third consecutive six ends the extra rolls.',
      ),
      (
        'Release coins in solo play',
        'When you are the only human and every unfinished coin is in the yard, Watch ad releases up to two coins onto your start square before you roll. If three coins have finished, it releases the last one. Cancel skips the offer for your next five rolls.',
      ),
      (
        'Win together',
        'In four-player team mode, both teammates must finish all their coins to win. Watch the player name and colour above the board before each roll.',
      ),
    ],
    [
      BoardExample(
        'Count an exact finish',
        [
          ['●', '1', '2', '🏠'],
        ],
        'From the coin, count the next square as 1. A roll of 3 reaches home. A roll of 4 overshoots.',
      ),
    ],
  ),
  'snake': GameGuide(
    'Steer the moving snake toward food and leave yourself a clear route out after every bite.',
    [
      (
        'Turn with a swipe',
        'Swipe up, down, left or right anywhere on the board. One swipe sets the direction until the next turn. To go back the way you came, make two separate right-angle turns. A direct reversal is ignored.',
      ),
      (
        'Grow and score',
        'Normal food adds one body block and 10 points. Golden food gives 50 points. Every fifth food adds another 25. As the tail gets longer, turn early enough to avoid cutting across your own body.',
      ),
      (
        'Choose the boundaries',
        'Easy moves at a slower, steady pace. Medium, Hard and Endless start at the same speed and get faster as you eat. Hard adds rocks. Hitting yourself, a rock or a solid wall ends the run. In Endless you can leave one edge and reappear at the opposite edge. Filling the available board completes it.',
      ),
      (
        'Choose a skin',
        'Select a color in setup before you tap Play. The color changes how the snake looks on the Meadow board.',
      ),
    ],
  ),
  'number_merge': GameGuide(
    'Slide equal tiles together to make larger numbers and reach the target tile.',
    [
      (
        'Swipe the whole board',
        'Swipe horizontally or vertically. Every tile slides as far as possible toward that edge. When two equal neighbours meet they become one tile with double the value. Its value is added to your score.',
      ),
      (
        'Read the result',
        'Each tile merges at most once per swipe. Four adjacent twos moving left make two fours. Another left swipe can then combine the fours. A new 2 or 4 appears after a move that changes the board.',
      ),
      (
        'Keep space open',
        'An empty square gives the next move room to work. A full board can still move if two equal tiles touch along an edge. When no move remains, the round ends. Undo restores the previous move.',
      ),
      (
        'Pick a target',
        'Classic uses 4 × 4, Easy uses 5 × 5 and both target 2048. Hard targets 512 on 3 × 3. Use Continue after reaching a target, or choose Endless to play for your highest tile. Each mode saves its own board.',
      ),
    ],
    [
      BoardExample(
        'Before swiping left',
        [
          ['2', '2', '2', '2'],
        ],
        'All four tiles are equal. Read pairs from the left edge.',
      ),
      BoardExample(
        'After merging',
        [
          ['4', '4', '·', '·'],
        ],
        'Each pair makes one 4 for 8 points total. The game then adds a new tile in an empty square.',
      ),
    ],
  ),
  'connect_four': GameGuide(
    'Be the first to connect four discs of your colour on the seven-column board.',
    [
      (
        'Drop a disc',
        'Tap a column. Your disc falls to its lowest empty space, so you can choose the column but cannot choose a higher row. Full columns are closed. Take turns with a friend or a computer opponent.',
      ),
      (
        'Build or block',
        'Look horizontally, vertically and along both diagonals. For a diagonal, each higher disc needs support underneath. Before dropping support, check whether the opponent can use the square above to win.',
      ),
      (
        'Finish the match',
        'A line of at least four ends the round. A full board with no winner is a draw. Choose Casual for a single round or Best of three for a series.',
      ),
    ],
    [
      BoardExample(
        'A diagonal needs support',
        [
          ['·', '·', '·', 'R'],
          ['·', '·', 'R', 'Y'],
          ['·', 'R', 'Y', 'R'],
          ['R', 'Y', 'Y', 'Y'],
        ],
        'R connects from the bottom left to the top right. The discs under the diagonal support each higher red disc.',
      ),
    ],
  ),
  'mines': GameGuide(
    'Reveal every safe cell on the minefield. You win as soon as all safe squares are open.',
    [
      (
        'Make a safe start',
        'Tap a covered square to reveal it. The first tap is safe. A blank opens the surrounding empty area. A number tells you how many of its eight touching squares contain mines, including the diagonals.',
      ),
      (
        'Mark a deduction',
        'Long-press a covered square to flag it. Long-press again to remove the flag. Flag mode lets you use single taps to mark squares. Switch it off to reveal cells again.',
      ),
      (
        'Use two counting rules',
        'If a 1 touches just one covered square, that square contains a mine. If a 1 already touches a correctly flagged mine, its other neighbours are safe. Flags are reminders, so double-check them before relying on the count.',
      ),
      (
        'Finish safely',
        'Opening a mine ends the attempt. Watch ad to continue can undo that tap once per attempt. Choose a preset field or set the dimensions and mine count in Custom. Zoom in on large fields for more precise taps. Your completion time matters once you clear the field.',
      ),
      (
        'Reveal a safe square',
        'Tap Hint and select Watch ad to reveal a safe square. Cancel lets you return to the same board.',
      ),
    ],
    [
      BoardExample(
        'Read the top-left corner',
        [
          ['1', '?'],
          ['1', '1'],
        ],
        'The three numbers are already open. The top-left 1 touches just one covered square, marked ?. That square must be a mine.',
      ),
    ],
  ),
  'sliding': GameGuide(
    'Put the numbered tiles in reading order with the empty space at the bottom right, or rebuild the picture in Picture mode.',
    [
      (
        'Move into the gap',
        'Tap a tile immediately above, below, left or right of the empty square, or swipe it toward the gap. The tile slides into the gap, leaving a new gap where it started. Only a tile sharing an edge with the gap can move.',
      ),
      (
        'Work in sections',
        'Start by arranging the top row. Then work down, moving the gap around the next tile you want to position. Each move shifts one tile, so plan where the gap will end up as well.',
      ),
      (
        'Try a picture',
        'In Picture mode, use Preview to check which pieces belong together. During setup, tap Choose gallery picture and select Watch ad to open your gallery. Undo reverses your last move. Aim for fewer moves and a shorter time.',
      ),
    ],
    [
      BoardExample(
        'Last row before the move',
        [
          ['7', '·', '8'],
        ],
        'The middle square is empty. Tap 8 on its right.',
      ),
      BoardExample(
        'Last row after the move',
        [
          ['7', '8', '·'],
        ],
        'The tile moved left and the gap moved right. If the first two rows are ordered, the puzzle is solved.',
      ),
    ],
  ),
  'bricks': GameGuide(
    'Use the paddle to keep the ball in play until every breakable brick is gone.',
    [
      (
        'Serve and steer',
        'Tap the board to launch. Drag left or right to move the paddle beneath the returning ball. Watch where it is heading rather than following where it just bounced.',
      ),
      (
        'Aim the rebound',
        'Hit near the middle of the paddle for a steeper return. Hit nearer an edge to send the ball farther sideways. Use that angle to reach the sides of the brick wall or a stubborn last brick.',
      ),
      (
        'Collect bonuses',
        'Normal bricks take one hit for 10 points, reinforced bricks two for 30 and golden bricks three for 100. Catch falling power-ups with the paddle for extra width, balls, slower motion, a life or a temporary bottom shield.',
      ),
      (
        'Clear the level',
        'You start with one heart. Losing the last ball in play costs one heart. At game over, Watch ad to continue restores one heart once per run. Tap to serve again on the same level with your score and remaining bricks. Later layouts include moving bricks and indestructible obstacles.',
      ),
      (
        'Level checkpoints',
        'Each time you clear a level, the next level unlocks on this device. For example, clear level 4 and your next game starts at level 5. Leaving or choosing Play again resets the current board, points and power-ups. Your best score stays saved.',
      ),
    ],
  ),
  'color_connect': GameGuide(
    'Connect every matching pair of endpoints and fill every square of the board.',
    [
      (
        'Draw a path',
        'Press a coloured endpoint and drag across neighbouring squares until you reach its partner. Turn corners one square at a time. Paths run horizontally or vertically, and different colours need separate cells.',
      ),
      (
        'Repair a route',
        'Drag back along your path to shorten it. Start again from an endpoint to redraw that colour. Leave a way through narrow corridors for pairs that still need to cross the board.',
      ),
      (
        'Check every square',
        'Even if every pair is joined, an unused cell keeps the puzzle open. Look for a short path beside the gap that you can lengthen. Choose Symbols to distinguish pairs by shape, or try the daily board.',
      ),
    ],
    [
      BoardExample(
        'A filled 3 × 3 example',
        [
          ['A', '─', 'A'],
          ['B', '┌', 'C'],
          ['B', '└', 'C'],
        ],
        'The two A endpoints connect across the top. The two B endpoints connect down the left. To fill the remaining cells, route C from the middle right, left, down, then right.',
      ),
    ],
  ),
  'tower': GameGuide(
    'Stack moving blocks as high as possible by timing a single tap on each pass.',
    [
      (
        'Line up the edges',
        'The new block moves back and forth above the tower. Tap when it overlaps the block below. The overhanging part falls away, and the next block inherits the surviving width.',
      ),
      (
        'Build a perfect streak',
        'Close alignment counts as perfect and keeps the width. A normal landing earns 1 point and a perfect landing earns 3. Every five consecutive perfect placements add 10 bonus points and can restore some lost width.',
      ),
      (
        'Keep a landing zone',
        'A partial overlap is enough to survive. If the block misses, Watch ad to continue restores half the lost width and lets you retry the placement once per run. Higher blocks travel faster, so watch the leading edge as it approaches the tower.',
      ),
    ],
    [
      BoardExample(
        'A block lands one space right',
        [
          ['·', '■', '■', '■'],
          ['■', '■', '■', '·'],
        ],
        'The upper block overlaps the base in the two middle columns. The rightmost piece falls and the next block is two columns wide.',
      ),
    ],
  ),
  'word_search': GameGuide('Find every listed word hidden in the letter grid.', [
    (
      'Select a word',
      'Press its first letter, drag in one straight line through the remaining letters, then release on the final letter. You can also trace the same word from its last letter back to its first.',
    ),
    (
      'Scan in lines',
      'Look across rows, down columns and along diagonals. A word cannot bend around a corner. A correct selection stays highlighted and marks the word as found. An incorrect selection clears so you can try again.',
    ),
    (
      'Choose a challenge',
      'Pick a difficulty and collection. Relax lets you search at your own pace. Challenge runs against the clock. Daily gives you a dated puzzle. If time runs out in Challenge, Watch ad to continue gives you 30 more seconds once per puzzle. Found words stay highlighted.',
    ),
    (
      'Play another puzzle',
      'Play next gives you a new set of words from your collection. Relax and Challenge avoid recently played words on this device. Daily keeps the same puzzle until midnight.',
    ),
  ]),
  'boxes': GameGuide(
    'Claim more boxes than the other player by drawing their final sides.',
    [
      (
        'Place one edge',
        'Tap midway between two neighbouring dots in a row or column. One tap draws one unused edge. An ordinary move passes the turn to the other colour.',
      ),
      (
        'Close a box',
        'When your edge completes the fourth side, the box belongs to you, even if the opponent drew its first three sides. Score one point and take another turn. One shared edge can close two boxes for two points.',
      ),
      (
        'Watch for chains',
        'Before choosing an edge, count how many sides the two neighbouring boxes would have afterward. Giving a box its third side may let the opponent close it and keep playing. When every edge is drawn, compare the scores.',
      ),
    ],
    [
      BoardExample(
        'One edge, two boxes',
        [
          ['●', '─', '●', '─', '●'],
          ['│', '·', '?', '·', '│'],
          ['●', '─', '●', '─', '●'],
        ],
        'The two squares share the missing vertical edge marked ?. Tap between the middle dots to claim both boxes and take another turn.',
      ),
    ],
  ),
  'lamp_circuit': GameGuide(
    'Switch off all the lamps using as few taps as possible.',
    [
      (
        'Tap a cross',
        'A tap flips the chosen lamp and its neighbours directly above, below, left and right. A lit lamp goes dark and a dark one lights. Diagonal neighbours keep their state. At a corner only three lamps flip.',
      ),
      (
        'Plan overlapping taps',
        'A lamp affected twice ends in its original state. If you need to switch off two adjacent areas, check which lights their crosses share before making the second tap.',
      ),
      (
        'Get a lamp hint',
        'Choose Hint and then Watch ad to highlight a lamp on a solution path. Tapping that lamp can briefly light up more of the board.',
      ),
      (
        'Work downward',
        'Try a small board first. After deciding the first row of taps, tap directly beneath a lit lamp in the row above to turn it off. Check the bottom row and adjust your opening if lights remain.',
      ),
    ],
    [
      BoardExample(
        'Tap the center sun',
        [
          ['·', '☀', '·'],
          ['☀', '☀', '☀'],
          ['·', '☀', '·'],
        ],
        'All five lit lamps belong to the same cross. Tapping the center switches all five off in one move.',
      ),
    ],
  ),
  'orbit_hop': GameGuide(
    'Send the satellite through consecutive glowing arcs and build the longest streak.',
    [
      (
        'Watch a pass',
        'The satellite circles automatically. Locate the highlighted arc on its current ring, then follow the satellite until it enters that section.',
      ),
      (
        'Tap for the jump',
        'Tap the board while the satellite is inside the arc. You only need to time the tap. A successful hop scores one and sets up the next target. A tap outside the window ends the run.',
      ),
      (
        'Read the new orbit',
        'As your streak grows, the satellite speeds up, the target gets narrower and the direction can change. Find the new arc after each hop before tapping again.',
      ),
      (
        'Once per attempt',
        'After a miss, Watch ad to continue gives you another approach to the same arc with your streak intact.',
      ),
    ],
  ),
  'pocket_curling': GameGuide(
    'Slide a stone as close as possible to the center of the target.',
    [
      (
        'Set up a shot',
        'Touch the launch stone, drag upward toward the target, then release. Drag length sets the strength and the direction sets the line. A very short drag will not launch the stone.',
      ),
      (
        'Adjust your next shot',
        'Wait for the stones to settle. If the first stone stops short, extend the next drag. Stones rebound from the sides and can knock an earlier stone closer to the target or farther away.',
      ),
      (
        'Decide the winner',
        'Solo gives three shots and scores the nearest stone out of 100. In Two players you alternate for six shots total. After the final stones settle, the player with the closest stone wins.',
      ),
    ],
  ),
  'pipe_garden': GameGuide(
    'Connect every pipe tile to the blue source and seal every open end.',
    [
      (
        'Preview a correct orientation',
        'Tap Hint and choose Watch ad. Rotate the outlined pipe until its openings match the gold guide.',
      ),
      (
        'Turn a pipe',
        'Tap a tile to rotate it a quarter turn clockwise. Follow the water from the blue source. Wet pipes change colour, showing how far the connected network reaches.',
      ),
      (
        'Match both openings',
        'A pipe pointing right needs its neighbour to open left. If their ends face different ways, water cannot pass. An opening facing off the board also leaks. Start at corners and plant endpoints, which have fewer possible connections.',
      ),
      (
        'Check every branch',
        'A plant may already be watered while a side branch leaks elsewhere. Trace every branch from the source until the whole network is wet with no unmatched openings.',
      ),
    ],
    [
      BoardExample(
        'Turn the middle pipe',
        [
          ['→', '│', '←'],
        ],
        'The source opens right and the endpoint opens left. Tap the vertical pipe once to turn it horizontal and join both openings.',
      ),
    ],
  ),
  'shadow_courier': GameGuide(
    'Reach the exit gate one step at a time while sentries patrol.',
    [
      (
        'Read the next turn',
        'Find your diamond and the green flag. Each red sentry follows a fixed line and turns back at each end. The arrow points to the gold ring where it will land next. Dark brick walls stay in place.',
      ),
      (
        'Move one square',
        'Swipe up, down, left or right to move one square. Swiping into a wall or off the board costs no turn. You can step onto a square as a guard leaves it, but entering a gold ring or swapping places with a guard gets you caught.',
      ),
      (
        'Wait for an opening',
        'Tap your diamond to stay in place for one turn. All guards advance and the wait counts as a move. If a ring is already on your square, move away instead. Time each crossing to reach the flag.',
      ),
      (
        'Once per attempt',
        'After a capture, you can watch an ad or spend 5 coins to return to the last turn with a safe route to the flag. If you walked into a trap, this can take you back several steps.',
      ),
    ],
    [
      BoardExample(
        'Avoid a head-on swap',
        [
          ['·', '·', '·'],
          ['P', 'S', '·'],
        ],
        'If the sentry S is moving left onto P’s square, stepping right into S’s old square gets you caught. The empty square above P offers an escape if no other ring covers it.',
      ),
    ],
  ),
  'jump_garden': GameGuide(
    'Remove pegs by jumping until just one peg remains.',
    [
      (
        'Find a winning jump',
        'Tap Hint for a jump that still leads to a single peg. Choose Watch ad to highlight the peg and landing hole. If the position cannot be solved, use Undo to backtrack.',
      ),
      (
        'Choose the landing',
        'Tap a peg, then tap an empty hole exactly two spaces away in a straight horizontal or vertical line. The square between the start and the landing must contain another peg.',
      ),
      (
        'Read the result',
        'The selected peg moves to the empty hole. The peg it jumped over disappears. Each successful jump reduces the peg count by one.',
      ),
      (
        'Preserve the next jump',
        'Before taking a jump, look for a pair that will still be adjacent afterward with an empty hole beyond. Two isolated pegs cannot finish the puzzle. Use Undo to try a different order.',
      ),
    ],
    [
      BoardExample(
        'Choose the left peg',
        [
          ['●', '●', '○'],
        ],
        'The middle peg has an empty hole directly beyond it.',
      ),
      BoardExample(
        'Tap the right hole',
        [
          ['○', '○', '●'],
        ],
        'The jumping peg lands on the right. Its starting hole and the middle hole are now empty.',
      ),
    ],
  ),
  'parcel_sprint': GameGuide(
    'Collect the numbered parcels in order and return each to the depot within the step budget.',
    [
      (
        'Follow the current delivery',
        'Read the next parcel number. Swipe once per square to walk toward it, routing around walls. On arrival the instruction changes to Return to depot. Deliver this parcel before collecting the next.',
      ),
      (
        'Plan the return',
        'Picking up a parcel temporarily closes its square to re-entry. The lock counts down as you move, so plan a route out that does not require an immediate step back through the pickup.',
      ),
      (
        'Budget the full trip',
        'Count the steps to the parcel and back to the flag, then leave room for later deliveries. Deliver the last parcel within the displayed allowance to finish. Running out of steps ends the attempt.',
      ),
      (
        'Once per attempt',
        'Watch ad to continue adds five steps to your current delivery when your allowance runs out.',
      ),
    ],
    [
      BoardExample(
        'A delivery with a detour',
        [
          ['⚑', '·', '①'],
          ['·', '■', '·'],
          ['·', '·', '·'],
        ],
        'Starting at the depot flag, two right swipes reach parcel 1. Two left swipes deliver it. The wall in the center cannot be used as a shortcut.',
      ),
    ],
  ),
  'signal_sort': GameGuide(
    'Sort moving tokens by swiping toward the matching symbol before each token leaves the belt.',
    [
      (
        'Read the two routes',
        'Compare the token with the symbols displayed at the left and right. Swipe horizontally toward the matching side. Use the symbols to decide each swipe even when the colour is easy to recognise.',
      ),
      (
        'Beat the belt',
        'Each correct sort adds one to your score. A wrong direction or a token that escapes counts as a miss. The third miss ends the shift.',
      ),
      (
        'Adapt to the swap',
        'Every tenth correct sort swaps the routes. After the change, find the matching symbol again before making a habitual swipe. Tokens travel faster as your score grows.',
      ),
      (
        'Once per attempt',
        'On the third miss, Watch ad to continue restores one chance. The belt starts the next token with the same routes and score.',
      ),
    ],
  ),
  'beat_echo': GameGuide(
    'Repeat an expanding sequence of pad flashes in the exact order shown.',
    [
      (
        'Watch and listen',
        'Each pad has its own tone. Listen for the same tone when you tap that pad. Use your phone’s media volume to adjust the sound. In Silent mode, follow the flashes and symbols, including any pad that flashes twice.',
      ),
      (
        'Echo the whole sequence',
        'When Your turn appears, tap each pad once for each flash in order. If the pattern was top left, bottom right, top left, the third tap must return to top left.',
      ),
      (
        'Add one beat',
        'A correct round adds one new beat to the end. Watch the entire replay and repeat it from the beginning. A wrong pad ends the run. Group longer sequences into pairs to remember them.',
      ),
      (
        'Once per attempt',
        'After a wrong tap, Watch ad to continue replays the same sequence. Repeat it from the first pad to finish the round.',
      ),
    ],
  ),
  'balance_cargo': GameGuide(
    'Place crates on the beam and keep it balanced for as many placements as possible.',
    [
      (
        'Place a crate',
        'Touch the crate at the top, drag it onto a beam position and release. Read its weight and check the next crate before you choose the side. Each placed crate adds one to your score.',
      ),
      (
        'Use distance as well as weight',
        'A crate farther from the pivot pulls harder. Equal weights at matching distances on opposite sides balance. Put heavy crates near the middle when you want a smaller change.',
      ),
      (
        'Plan around locked bays',
        'Each bay locks after a drop. The number on the lock counts down as you place four crates in other bays. The larger number below it is the weight already there. Dropping onto a locked bay returns the same crate and leaves the countdown and score as they were.',
      ),
      (
        'Correct a tilt quickly',
        'Watch the turning force. Values from −14 through +14 are safe. Beyond that range you have about one second to counterbalance the load. If the beam stays overloaded it tips and the run ends.',
      ),
      (
        'Once per attempt',
        'If the beam tips, continuing restores the last stable arrangement, including the locks, score and both crates.',
      ),
    ],
    [
      BoardExample(
        'Equal turning forces',
        [
          ['1', '·', '·', '▲', '3', '·', '·'],
        ],
        'Imagine a 1 kg crate three units left of a pivot. A 3 kg crate one unit to its right would balance it. Weight multiplied by distance is the same on each side.',
      ),
    ],
  ),
  'block_blast': GameGuide(
    'Fit polyomino blocks onto the 8 × 8 grid to clear full lines and build combo streaks.',
    [
      (
        'Place three pieces at a time',
        'Drag any piece from the tray onto empty squares on the 8 × 8 board, or tap a piece and tap the target spot. Once all three pieces are placed, three fresh blocks arrive.',
      ),
      (
        'Clear rows and columns',
        'Completely filling any 8-square horizontal row or vertical column clears it cleanly for bonus points. Hovering highlights lines that are ready to clear.',
      ),
      (
        'Chain combos or beat the clock',
        'Clearing multiple lines in one drop or clearing lines on consecutive moves builds your combo multiplier. In Timed mode, start with 90 seconds and earn +5 seconds for every cleared line.',
      ),
      (
        'Once per attempt',
        'When the tray is blocked, Watch ad to continue clears just enough space for one remaining piece. If the clock expires, it adds 30 seconds. Both share one continue per run.',
      ),
    ],
    [
      BoardExample(
        'Multi-line clear setup',
        [
          ['🧱', '🧱', '·', '🧱', '🧱', '🧱', '🧱', '🧱'],
          ['·', '·', '·', '·', '·', '·', '·', '·'],
        ],
        'Drop a 1 × 1 block into the gap to clear the entire row at once and keep your streak alive.',
      ),
    ],
  ),
  'gem_crush': GameGuide(
    'Swap adjacent gems to form lines of three or more and trigger chain cascades.',
    [
      (
        'Tap or swipe to match',
        'Swipe a gem toward an orthogonal neighbor (or tap both) to swap them. Swaps only stick if they create a line of 3+ matching gems or trigger a Prism gem.',
      ),
      (
        'Craft power gems',
        'Match 4 in a line to forge a Row or Column Blaster that sweeps an entire line when matched. Match 5 in a line or an L/T shape to forge a rainbow Prism gem that clears every gem of the swapped colour.',
      ),
      (
        'Chain cascades',
        'Gravity drops new gems down from the top after each clear. Automatic chain reactions multiply the points earned from every cascade.',
      ),
    ],
    [
      BoardExample(
        'Line Blaster match',
        [
          ['💎', '💎', '💎', '💎'],
        ],
        'Four identical gems in one row create a Line Blaster gem.',
      ),
    ],
  ),
  'tube_sort': GameGuide(
    'Sort mixed coloured liquids so each glass tube holds four matching layers of one colour.',
    [
      (
        'Pour matching top colours',
        'Tap a tube to pick up its top layer, then tap a destination tube that has free space and either is empty or shows the exact same colour on top.',
      ),
      (
        'Move whole matching blocks',
        'All contiguous matching layers at the top of the source tube pour together as far as space allows.',
      ),
      (
        'Use tools wisely',
        'Use your one free Undo to take back a pour. Each additional Undo costs 5 coins or one rewarded ad. Reset restores your free Undo. Tap +1 Tube and choose Watch ad to add one empty tube per attempt. To start the same puzzle again, tap Reset and confirm.',
      ),
    ],
  ),
  'solitaire': GameGuide(
    'Move all 52 cards into the four suited Foundations sorted upward from Ace to King.',
    [
      (
        'Build descending alternating runs',
        'In the seven Tableau columns, place cards in descending rank and alternating colour (for example, red 7 onto black 8). Only a King or a stack headed by a King can move to an empty column.',
      ),
      (
        'Draw from Stock and Waste',
        'Tap the face-down Stock pile in the top-left to deal 1 or 3 cards to the Waste pile depending on your chosen mode. Tap again to recycle Waste when Stock runs dry.',
      ),
      (
        'Quick moves, hints, and Auto-finish',
        'Tap a card once to select it and tap a destination to move, or double-tap a selected card to send it straight to a Foundation or Tableau. Once every Tableau card is face up and Stock/Waste are empty, tap Auto to finish cleanly.',
      ),
    ],
  ),
  'nonogram': GameGuide(
    'Use number clues beside each row and column to fill squares and reveal the hidden picture.',
    [
      (
        'Read run-length clues',
        'Numbers tell you the lengths of consecutive filled groups in that row or column, separated by at least one empty square. A clue of "3 1" means a block of three filled cells, one or more blanks, then one filled cell.',
      ),
      (
        'Fill ■ or Mark ×',
        'Tap or drag across cells using Fill ■ to shade them, or switch to Mark × (or long-press any cell) to mark cells you have deduced must remain empty.',
      ),
      (
        'Watch dimmed clues and lives',
        'Satisfied row and column clues dim automatically. In 3 Lives mode, shading a wrong cell costs a heart; Free Logic lets you experiment freely until every clue matches.',
      ),
      (
        'Once per attempt',
        'In 3 Lives, Watch ad to continue restores one heart after the last mistake. Your marks and elapsed time carry over.',
      ),
    ],
    [
      BoardExample(
        'Row clue: 2 1',
        [
          ['■', '■', '·', '■', '·'],
        ],
        'Two consecutive filled cells, at least one gap, followed by one filled cell.',
      ),
    ],
  ),
  'checkers': GameGuide(
    'Capture every opponent piece—or block all of their legal moves—across the dark diagonals.',
    [
      (
        'Move and promote to King',
        'Pieces move diagonally forward one square onto dark tiles. Reaching the far back row crowns your piece as a King (♛), letting it move and capture backward as well.',
      ),
      (
        'Mandatory captures and multi-jumps',
        'If an opponent piece sits diagonally adjacent with an empty square beyond it, jumping over it to capture is mandatory. When a capture lands near another jumpable piece, the same piece must continue jumping in one chain.',
      ),
      (
        'Outsmart the opponent',
        'Protect your back row to deny enemy Kings, control the center squares, and force trades when ahead. Play Two players pass-and-play or challenge Easy/Hard computer.',
      ),
      (
        'Once per attempt',
        'After a loss or draw against the computer, Watch ad to continue takes you back up to two turns per side. A multi-jump counts as one turn.',
      ),
    ],
  ),
  'reversi': GameGuide(
    'Control the majority of the 64 discs by outflanking opponent lines horizontally, vertically, or diagonally.',
    [
      (
        'Outflank to flip',
        'Place a disc on an empty square highlighted with a dot so it brackets one or more opponent discs between your new disc and another disc of your colour. Every bracketed disc flips to your side.',
      ),
      (
        'Passing turns automatically',
        'If a player has no legal outflanking move, their turn passes automatically. The game ends once the board fills or neither side has a legal move.',
      ),
      (
        'Target corners and edges',
        'Corner discs can never be flipped once claimed, while squares diagonally adjacent to open corners often hand the corner away. Higher disc count when the board locks wins!',
      ),
      (
        'Once per attempt',
        'After a loss or draw against the computer, Watch ad to continue returns you to a playable turn within the last two placements per side, when available.',
      ),
    ],
  ),
  'sky_dash': GameGuide(
    'Keep the bird airborne through narrow sky gates and collect golden coins as speed ramps up.',
    [
      (
        'Tap to flap',
        'Gravity pulls your bird down continuously once you launch. Tap anywhere on the canvas to give a quick upward wing beat.',
      ),
      (
        'Clear gates and grab coins',
        'Each pipe gate passed earns +1 point, and golden coins floating near gate openings award +2 bonus points.',
      ),
      (
        'Classic vs Turbo',
        'Classic builds speed steadily from a calm start, while Turbo drops you straight into faster scrolling and tighter gates.',
      ),
      (
        'Once per attempt',
        'After a crash, Watch ad to continue keeps your score and coins. Tap when you are ready to approach the next gate.',
      ),
    ],
  ),
};
