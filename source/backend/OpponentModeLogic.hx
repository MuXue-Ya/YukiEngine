package backend;

/** SeiunEngine playOpponent semantics: flip mustPress at chart load and invert health/death. */
class OpponentModeLogic
{
	public static inline function originalPlayerMustPress(sectionMustHit:Bool, rawNoteData:Int):Bool
		return rawNoteData > 3 ? !sectionMustHit : sectionMustHit;

	public static function hasOriginalOpponentNotes(sectionMustHit:Bool, sectionNotes:Array<Dynamic>):Bool
	{
		if (sectionNotes == null) return false;
		for (row in sectionNotes)
			if (row != null && row.length > 1 && !originalPlayerMustPress(sectionMustHit, Std.int(row[1]))) return true;
		return false;
	}

	/** SeiunEngine: `if (playOpponent) gottaHitNote = !gottaHitNote;` */
	public static inline function mapMustPress(originalPlayerSide:Bool, opponentMode:Bool, songHasOpponentNotes:Bool):Bool
		return opponentMode ? !originalPlayerSide : originalPlayerSide;

	/** SeiunEngine: health gain/loss and death check are all inverted. */
	public static inline function healthDelta(normalDelta:Float, opponentMode:Bool):Float
		return opponentMode ? -normalDelta : normalDelta;

	/** SeiunEngine: no extra note X offset; the strum group decides left/right. */
	public static inline function noteOnRightSide(noteMustPress:Bool, opponentMode:Bool, hasOpponentNotes:Bool):Bool
		return !opponentMode && noteMustPress;

	/** SeiunEngine `playOpponent ? boyfriend : dad`: opponent mode controls dad, normal mode stays boyfriend. */
	public static inline function controlledNoteActorIsBoyfriend(opponentMode:Bool):Bool
		return !opponentMode;

	/** mustPress was flipped at load time, so in opponent mode the auto side (mustPress=false)
		plays the original player character, matching Seiun's `playOpponent ? boyfriend : dad`. */
	public static inline function noteVocalIsBoyfriend(noteMustPress:Bool, opponentMode:Bool):Bool
		return opponentMode ? !noteMustPress : noteMustPress;
}
