package backend;

/** Pure runtime ownership and health mapping for opponent-play mode. */
class OpponentModeLogic
{
	public static inline function originalPlayerMustPress(sectionMustHit:Bool, rawNoteData:Int):Bool
	{
		return rawNoteData > 3 ? !sectionMustHit : sectionMustHit;
	}

	public static function hasOriginalOpponentNotes(sectionMustHit:Bool, sectionNotes:Array<Dynamic>):Bool
	{
		if (sectionNotes == null) return false;
		for (row in sectionNotes)
		{
			if (row != null && row.length > 1 && !originalPlayerMustPress(sectionMustHit, Std.int(row[1]))) return true;
		}
		return false;
	}

	public static inline function mapMustPress(originalPlayerSide:Bool, opponentMode:Bool, songHasOpponentNotes:Bool):Bool
	{
		if (!opponentMode) return originalPlayerSide;
		return songHasOpponentNotes ? !originalPlayerSide : true;
	}

	public static inline function healthDelta(normalDelta:Float, opponentMode:Bool):Float
		return opponentMode ? -normalDelta : normalDelta;

	/** true means the final note belongs on the right/original-player visual lane. */
	public static inline function noteOnRightSide(noteMustPress:Bool, opponentMode:Bool, hasOpponentNotes:Bool):Bool
		return opponentMode ? (hasOpponentNotes && !noteMustPress) : noteMustPress;

	public static inline function controlledNoteActorIsBoyfriend(opponentMode:Bool):Bool
		return !opponentMode;

	public static inline function noteVocalIsBoyfriend(noteMustPress:Bool, opponentMode:Bool):Bool
		return opponentMode ? !noteMustPress : noteMustPress;

}
