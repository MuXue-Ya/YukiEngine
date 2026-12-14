import debug.FpsStats;

// Run from the repository root: sh tests/fps-stats.sh
class FpsStatsTest
{
	static function expect(actual:Float, expected:Float, label:String):Void
	{
		if (Math.abs(actual - expected) > 0.0001) throw label + ': expected ' + expected + ', got ' + actual;
	}

	static function main():Void
	{
		// empty window
		expect(FpsStats.lowFps([], 0), 0, 'lowFps empty');
		expect(FpsStats.avgMs([], 0), 0, 'avgMs empty');

		// steady 10ms frames (n=100) -> 100 fps, avg 10ms
		var steady:Array<Float> = [for (i in 0...100) 10.0];
		expect(FpsStats.lowFps(steady, 100), 100, 'lowFps steady');
		expect(FpsStats.avgMs(steady, 100), 10, 'avgMs steady');

		// 99 steady 10ms + 1 slow 30ms: worst 1% -> 1000/30 = 33.3 -> ceil 34
		var spike:Array<Float> = [for (i in 0...100) 10.0];
		spike[47] = 30.0;
		expect(FpsStats.lowFps(spike, 100), 34, 'lowFps one spike');
		expect(FpsStats.avgMs(spike, 100), 10.2, 'avgMs one spike');

		// two slow frames at n=200 (worst count = 2): (50+50)/2=50ms -> 20 fps
		var two:Array<Float> = [for (i in 0...200) 10.0];
		two[0] = 50.0;
		two[199] = 50.0;
		expect(FpsStats.lowFps(two, 200), 20, 'lowFps two spikes');

		// short window (n<100): worst count is 1
		var short:Array<Float> = [for (i in 0...50) 10.0];
		short[10] = 20.0;
		expect(FpsStats.lowFps(short, 50), 50, 'lowFps short window');

		// round1
		expect(FpsStats.round1(10.24), 10.2, 'round1 down');
		expect(FpsStats.round1(10.36), 10.4, 'round1 up');

		Sys.println('PASS: FpsStats lowFps/avgMs/round1');
	}
}
