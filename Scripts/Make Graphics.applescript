use AppleScript version "2.8"
use scripting additions

tell application "Sketch"
	close every document saving no
	set theDoc to make new document
	tell theDoc
		
		set aBox to make new box with properties {x position:20, y position:40, width:100, height:80}
		tell aBox
			set stroke thickness to 3
			set stroke color to {65535, 0, 0}
			set fill color to {0, 65535, 0}
		end tell
		
		set anOval to make new oval with properties {x position:140, y position:40, width:100, height:100}
		tell anOval
			set stroke thickness to 3
			set stroke color to {65535, 65535, 0}
			set fill color to {0, 65535, 65535}
		end tell
		
		set aLine to make new line with properties {x position:260, y position:40, width:100, height:100}
		tell aLine
			set stroke color to {0, 0, 0}
			set stroke thickness to 3
			# can't set fill color on a line
		end tell
		
		set aTextArea to make new text area ¬
			with properties {x position:20, y position:340, width:600, height:100} ¬
			with data "Hello, Sketch!"
		
		tell aTextArea
			set text contents to "Hello, Sketch!"
			set font to "Helvetica-Bold"
			set size to 40
		end tell
		
		set aList to graphic objects
		
	end tell
end tell

