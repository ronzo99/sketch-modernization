use AppleScript version "2.8"
use scripting additions

tell application "Sketch"
	close every document saving no
	set theDoc to make new document
	tell theDoc
		
		set aBox to make new box with properties {x position:20, y position:40, width:100, height:80}
		tell aBox
			set stroke size to 3
			set stroke color to {65535, 0, 0}
			set fill color to {0, 65535, 0}
		end tell
		
		set anOval to make new oval with properties {x position:140, y position:40, width:100, height:100}
		tell anOval
			set stroke size to 3
			set stroke color to {65535, 65535, 0}
			set fill color to {0, 65535, 65535}
		end tell
		
		set aLine to make new line with properties {x position:260, y position:40, width:100, height:100}
		tell aLine
			set stroke color to {0, 0, 0}
			set stroke size to 5
			# can't set fill color on a line
		end tell
		
		set taProps to {x position:20, y position:200, width:300, height:100}
		set taProps to taProps & {font:"Helvetica", size:40}
		set taProps to taProps & {stroke size:3, stroke color:{0, 0, 0}, fill color:{0, 65535, 65535}}
		
		set aTextArea to make new text area ¬
			with properties taProps ¬
			with data "Hello, Sketch!"
		
		tell aTextArea
			set font of word 2 to "Helvetica-Bold"
			set color of word 2 to {65535, 0, 0}
		end tell
		
		properties of aTextArea
		
		set aList to graphics
		
	end tell
end tell

