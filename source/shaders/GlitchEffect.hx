package shaders;

import flixel.system.FlxAssets.FlxShader;
import openfl.filters.BitmapFilterShader;

/**
 * 经典 FNF Glitch / 扭曲波浪效果(兼容老版 Psych / OS-Engine 的 addGlitchEffect Lua 接口)。
 * 同时提供:
 *  - shader: 给精灵用的 FlxShader(flixel_texture2D(bitmap, ...))
 *  - filterShader: 给摄像机 filters 用的 BitmapFilterShader(openfl_Texture)
 */
class GlitchEffect
{
	public var shader(default, null):GlitchShader = new GlitchShader();
	public var filterShader(default, null):GlitchFilterShader = new GlitchFilterShader();
	public var waveSpeed(default, set):Float = 0.1;
	public var waveFrequency(default, set):Float = 0.1;
	public var waveAmplitude(default, set):Float = 0.1;

	public function new(waveSpeed:Float = 0.1, waveFrequency:Float = 0.1, waveAmplitude:Float = 0.1):Void
	{
		shader.uTime.value = [0];
		filterShader.uTime.value = [0];
		this.waveSpeed = waveSpeed;
		this.waveFrequency = waveFrequency;
		this.waveAmplitude = waveAmplitude;
	}

	public function update(elapsed:Float):Void
	{
		var t:Float = (shader.uTime.value != null && shader.uTime.value.length > 0) ? shader.uTime.value[0] + elapsed : elapsed;
		shader.uTime.value = [t];
		filterShader.uTime.value = [t];
	}

	function set_waveSpeed(v:Float):Float
	{
		waveSpeed = v;
		shader.uSpeed.value = [waveSpeed];
		filterShader.uSpeed.value = [waveSpeed];
		return v;
	}

	function set_waveFrequency(v:Float):Float
	{
		waveFrequency = v;
		shader.uFrequency.value = [waveFrequency];
		filterShader.uFrequency.value = [waveFrequency];
		return v;
	}

	function set_waveAmplitude(v:Float):Float
	{
		waveAmplitude = v;
		shader.uWaveAmplitude.value = [waveAmplitude];
		filterShader.uWaveAmplitude.value = [waveAmplitude];
		return v;
	}
}

class GlitchShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header
		uniform float uTime;
		uniform float uSpeed;
		uniform float uFrequency;
		uniform float uWaveAmplitude;

		vec2 sineWave(vec2 pt)
		{
			float safeX = (abs(pt.x) > 0.001) ? pt.x : 0.001;
			float safeY = (abs(pt.y) > 0.001) ? pt.y : 0.001;
			float offsetX = sin(pt.y * uFrequency + uTime * uSpeed) * (uWaveAmplitude / safeX * pt.y);
			float offsetY = sin(pt.x * uFrequency - uTime * uSpeed) * (uWaveAmplitude / safeY * pt.x);
			return vec2(pt.x + offsetX, pt.y + offsetY);
		}

		void main()
		{
			vec2 uv = sineWave(openfl_TextureCoordv);
			gl_FragColor = flixel_texture2D(bitmap, uv);
		}
	')

	public function new()
	{
		super();
	}
}

class GlitchFilterShader extends BitmapFilterShader
{
	@:glFragmentSource("varying vec2 openfl_TextureCoordv;
		uniform sampler2D openfl_Texture;

		uniform float uTime;
		uniform float uSpeed;
		uniform float uFrequency;
		uniform float uWaveAmplitude;

		vec2 sineWave(vec2 pt) {
			float safeX = (abs(pt.x) > 0.001) ? pt.x : 0.001;
			float safeY = (abs(pt.y) > 0.001) ? pt.y : 0.001;
			float offsetX = sin(pt.y * uFrequency + uTime * uSpeed) * (uWaveAmplitude / safeX * pt.y);
			float offsetY = sin(pt.x * uFrequency - uTime * uSpeed) * (uWaveAmplitude / safeY * pt.x);
			return vec2(pt.x + offsetX, pt.y + offsetY);
		}

		void main(void) {
			gl_FragColor = texture2D(openfl_Texture, sineWave(openfl_TextureCoordv));
		}")
	public function new()
	{
		super();
		uTime.value = [0];
	}
}
