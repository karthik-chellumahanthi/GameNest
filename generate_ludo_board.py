#!/usr/bin/env python3
"""
Ludo Board Image Generator
Creates a professional Ludo board PNG image with proper layout
"""

from PIL import Image, ImageDraw
import os

def create_ludo_board(width=800, height=800):
    """Create a Ludo board image"""
    
    # Create image with cream background
    img = Image.new('RGB', (width, height), color=(255, 248, 220))
    draw = ImageDraw.Draw(img)
    
    # Colors
    RED = (220, 20, 60)
    BLUE = (30, 144, 255)
    GREEN = (34, 177, 76)
    YELLOW = (255, 215, 0)
    BLACK = (0, 0, 0)
    WHITE = (255, 255, 255)
    LIGHT_GRAY = (220, 220, 220)
    
    cell_size = width // 15
    
    # Draw grid
    for i in range(16):
        x = i * cell_size
        draw.line([(x, 0), (x, height)], fill=LIGHT_GRAY, width=1)
        draw.line([(0, x), (width, x)], fill=LIGHT_GRAY, width=1)
    
    # Function to draw colored box
    def draw_box(x, y, color):
        x1 = x * cell_size + 1
        y1 = y * cell_size + 1
        x2 = (x + 1) * cell_size - 1
        y2 = (y + 1) * cell_size - 1
        draw.rectangle([x1, y1, x2, y2], fill=color, outline=BLACK, width=1)
    
    # RED HOME (top-left)
    for i in range(6):
        for j in range(6):
            if i == 0 or i == 5 or j == 0 or j == 5:
                draw_box(i, j, RED)
    
    # BLUE HOME (top-right)
    for i in range(6):
        for j in range(9, 15):
            if i == 0 or i == 5 or j == 9 or j == 14:
                draw_box(i, j, BLUE)
    
    # YELLOW HOME (bottom-left)
    for i in range(9, 15):
        for j in range(6):
            if i == 9 or i == 14 or j == 0 or j == 5:
                draw_box(i, j, YELLOW)
    
    # GREEN HOME (bottom-right)
    for i in range(9, 15):
        for j in range(9, 15):
            if i == 9 or i == 14 or j == 9 or j == 14:
                draw_box(i, j, GREEN)
    
    # CENTER
    for i in range(6, 9):
        for j in range(6, 9):
            draw_box(i, j, (255, 165, 0))
    
    # MAIN PATH (cross at middle rows/cols)
    # Horizontal path at row 7
    for j in range(15):
        if j < 6 or j > 8:  # Skip home zones
            draw_box(7, j, WHITE)
    
    # Vertical path at col 7
    for i in range(15):
        if i < 6 or i > 8:  # Skip home zones
            if not (i == 7 and (6 <= 7 <= 8)):
                draw_box(i, 7, WHITE)
    
    # Draw player labels in homes
    text_size = 30
    label_color = WHITE
    
    # Red home label
    draw.text((cell_size * 2, cell_size * 2), "A", fill=label_color)
    
    # Blue home label
    draw.text((cell_size * 12, cell_size * 2), "B", fill=label_color)
    
    # Yellow home label
    draw.text((cell_size * 2, cell_size * 12), "Y", fill=label_color)
    
    # Green home label
    draw.text((cell_size * 12, cell_size * 12), "G", fill=label_color)
    
    # Draw outer border
    draw.rectangle([(0, 0), (width-1, height-1)], outline=BLACK, width=3)
    
    return img

if __name__ == '__main__':
    # Generate board
    board = create_ludo_board(800, 800)
    
    # Save to assets directory
    output_path = 'assets/images/ludo_board.png'
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    board.save(output_path)
    print(f'Ludo board saved to {output_path}')
