package mvz2.vanilla;

import mvz2.vanilla.Behaviours.FrankensteinBehaviour;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.EndlessRunner;
import mvz2.vanilla.stages.IZombieRunner;
import mvz2.vanilla.stages.MinigameRunners;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.level.LevelEngine;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.Damage.DamageInput;
import pvzengine.level.StageDefinition.SpawnEntryDefinition;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

/**
 * Stage wave, thunderstorm, and Boss choreography controller for MVZ2 Prologue & Halloween Chapter 1,
 * with additive Wave 2 delegation to StageRegistry, AreaMechanics, MinigameRunners, IZombieRunner, and EndlessRunner
 * for Chapters 2–7, Arcade Minigames, Boss Revenges, I-Zombie Puzzles, and all 7 Endless modes.
 * Faithfully matches WaveStageBehaviour.cs + BossStageBehaviour.cs + FrankensteinStageBehaviour.cs.
 */
class PrologueStageRunner {
	static inline final ENEMY_RIGHT_BORDER:Float = 1050.0;

	// Wave 2 additive delegation fields (null/inactive during legacy Prologue & Halloween 1-1..1-11 runs)
	public var stageRegistry:Null<StageRegistry> = null;
	public var activeContext:Null<StageRuntimeContext> = null;
	public var areaState:Null<AreaRuntimeState> = null;
	public var minigames:Null<MinigameRunners> = null;
	public var iZombie:Null<IZombieRunner> = null;
	public var endless:Null<EndlessRunner> = null;

	var waveTimer:FrameTimer;
	var frankensteinTimer:FrameTimer = new FrameTimer(300);
	var bossWaveTimer:FrameTimer = new FrameTimer(200);
	var waveAnnouncementDelay:Int = 0;
	var pendingWaveNum:Int = 0;
	var pendingIsFinalWave:Bool = false;
	var victoryDelay:Int = 0;
	var spawnedFinalWave:Bool = false;
	var bossSpawned:Bool = false;
	var bossPhase:Int = 0; // 0=normal, 1=AFTER_FINAL_WAVE, 2=BOSS_FIGHT, 3=AFTER_BOSS
	var transformingZombie:Null<Entity>;
	var thunderTimer = new FrameTimer(150);
	var waveMaxHealth:Float = 0.0;
	var waveElapsedTicks:Int = 0;
	var redstoneChance:Int = -15;
	var endlessTimeout:Int = 0;
	var endlessIntermission:Int = 0;

	public function new() {
		waveTimer = new FrameTimer(300);
	}

	static function isLegacyCh1Stage(stageId:String):Bool {
		if (stageId == VanillaIDs.STAGE_PROLOGUE) return true;
		for (i in 1...12) {
			if (stageId == 'mvz2:halloween_$i') return true;
		}
		return false;
	}

	public function reset(level:LevelEngine):Void {
		activeContext = null;
		areaState = null;
		minigames = null;
		iZombie = null;
		endless = null;
		resetCoreTimers(level);

		// For non-Ch1 stages launched directly via startStage(), auto-bind AreaMechanics/Minigame/IZombie/Endless
		var sid = level.stage != null ? level.stage.id.full : "";
		if (sid.length > 0 && !isLegacyCh1Stage(sid) && sid != VanillaIDs.STAGE_HALLOWEEN_ENDLESS) {
			if (stageRegistry == null) stageRegistry = new StageRegistry();
			var spec = stageRegistry.getStage(sid);
			if (spec != null) {
				areaState = new AreaRuntimeState(spec.areaId);
				areaState.nightmareMode = spec.isNightmare;
				if (spec.isMinigame) {
					minigames = new MinigameRunners();
					minigames.startForStage(level, sid, level.difficulty);
				}
				if (spec.isIZombie) {
					iZombie = new IZombieRunner();
					iZombie.start(level, sid, level.difficulty);
				}
				if (spec.isEndless && !spec.isIZombie) {
					endless = new EndlessRunner();
					endless.start(level, sid);
				}
				activeContext = {
					spec: spec,
					areaState: areaState,
					minigames: minigames,
					iZombie: iZombie,
					endless: endless
				};
			}
		}
	}

	/** Additive reset entry point called by StageRegistry.setupStage(...) with pre-built runtime context. */
	public function resetWithContext(level:LevelEngine, ctx:StageRuntimeContext):Void {
		resetCoreTimers(level);
		activeContext = ctx;
		areaState = ctx != null ? ctx.areaState : null;
		minigames = ctx != null ? ctx.minigames : null;
		iZombie = ctx != null ? ctx.iZombie : null;
		endless = ctx != null ? ctx.endless : null;
	}

	function resetCoreTimers(level:LevelEngine):Void {
		waveTimer = new FrameTimer(level.stage.firstWaveSeconds * LevelEngine.TPS);
		frankensteinTimer.resetTime(300);
		bossWaveTimer.resetTime(200);
		waveAnnouncementDelay = 0;
		pendingWaveNum = 0;
		pendingIsFinalWave = false;
		victoryDelay = 0;
		spawnedFinalWave = false;
		bossSpawned = false;
		bossPhase = 0;
		transformingZombie = null;
		thunderTimer.resetTime(150);
		waveMaxHealth = 0.0;
		waveElapsedTicks = 0;
		redstoneChance = -15;
		endlessTimeout = 0;
		endlessIntermission = 0;
	}

	function spawnTransformerZombie(level:LevelEngine):Null<Entity> {
		var midLane = Std.int(Math.floor(level.maxLaneCount * 0.5));
		var z = level.spawn(VanillaIDs.ZOMBIE, new Vec3(ENEMY_RIGHT_BORDER, 0, level.getEntityLaneZ(midLane)));
		if (z != null) {
			// Exact FrankensteinTransformerBuff: untargetable by contraptions & invincible, STILL rendered visibly!
			z.isInvisible = true;
			z.isInvincible = true;
		}
		return z;
	}

	public function update(level:LevelEngine):Void {
		if (level.state != Playing) return;

		var stageId = level.stage.id.full;

		// Wave 2 additive per-tick hooks: AreaMechanics, I-Zombie, Minigames, ChapterHooks
		if (areaState != null) {
			AreaMechanics.updateArea(level, areaState, waveAnnouncementDelay > 0 || pendingIsFinalWave);
		}
		for (ch in VanillaContent.chapterHooks) {
			if (ch.onStageUpdate != null) ch.onStageUpdate(level, stageId);
		}
		if (iZombie != null) {
			iZombie.update(level);
			return;
		}
		if (minigames != null) {
			minigames.update(level);
		}

		if (stageId == VanillaIDs.STAGE_HALLOWEEN_6 && thunderTimer.runToExpired()) {
			level.thunderTicks = 30;
			level.playSound("thunder" + level.rng.nextInt(1, 4));
			thunderTimer.resetTime(150);
		}

		// Exact FrankensteinStageBehaviour.PostWave + FrankensteinStageBuff: storm & rain activate after wave 10!
		if (stageId == VanillaIDs.STAGE_HALLOWEEN_11 || stageId == VanillaIDs.STAGE_FRANKENSTEINS_REVENGE) {
			if (level.currentWave > 10 && !level.stormActive) {
				level.stormActive = true;
				thunderTimer.resetTime(150);
			}
			if (level.stormActive) {
				if (level.stormDarkTicks < 30) level.stormDarkTicks++;
				if (thunderTimer.runToExpired()) {
					level.thunderTicks = 30;
					level.playSound("thunder" + level.rng.nextInt(1, 4));
					thunderTimer.resetTime(150);
				}
			}
		}

		// Natural redstone is produced 1:1 by the Day Lawn Miner entity at (600, 0, 60).

		// 1. Post-Final-Wave / Boss Fight / Victory state machine
		if (spawnedFinalWave) {
			if (stageId == VanillaIDs.STAGE_HALLOWEEN_11 || stageId == VanillaIDs.STAGE_FRANKENSTEINS_REVENGE) {
				if (bossPhase == 0) {
					if (level.countAliveEnemies() > 0) return;
					bossPhase = 1;
					level.stormActive = true;
					level.bgmOverride = "fade_out";
					transformingZombie = spawnTransformerZombie(level);
					frankensteinTimer.resetTime(300);
					return;
				}
				if (bossPhase == 1) {
					level.bgmOverride = "fade_out";
					if (transformingZombie == null || transformingZombie.isDead || transformingZombie.removed) {
						transformingZombie = spawnTransformerZombie(level);
						if (transformingZombie == null) return;
						frankensteinTimer.resetTime(300);
					}
					if (frankensteinTimer.runToExpired()) {
						var boss = level.spawn(VanillaIDs.FRANKENSTEIN, transformingZombie.position.clone(), transformingZombie);
						if (boss == null) return;
						transformingZombie.remove();
						transformingZombie = null;
						FrankensteinBehaviour.doTransformationEffects(boss);
						bossSpawned = true;
						bossPhase = 2;
						level.bgmOverride = "halloween_boss";
						level.bossBarActive = true;
						bossWaveTimer.resetTime(200);
					}
					return;
				}
				if (bossPhase == 2) {
					var bosses = level.findEntities(e -> e.type == EntityTypes.BOSS && e.faction == 1);
					if (bosses.length == 0) {
						// Boss finished 210t death sequence & removed -> STATE_AFTER_BOSS!
						bossPhase = 3;
						level.bossBarActive = false;
						level.bgmOverride = "";
					} else {
						var anyAlive = false;
						for (b in bosses) {
							if (!b.isDead) {
								anyAlive = true;
								break;
							}
						}
						if (!anyAlive) {
							// Boss is playing 210t death sequence: fade out music and stop spawning waves!
							level.bgmOverride = "fade_out";
						} else {
							level.bgmOverride = "halloween_boss";
							level.bossBarActive = true;
							// Exact RunBossWave: periodic zombie support waves during boss fight!
							if (bossWaveTimer.runToExpired()) {
								spawnWave(level, level.totalWaves, false, 8);
								bossWaveTimer.resetTime(level.rng.nextInt(540, 660));
							}
						}
						return;
					}
				}
			} else if (activeContext != null && activeContext.spec.bossId.length > 0 && stageRegistry != null) {
				// Ch2–Ch7 Boss / Boss Revenge generic state machine (delegates boss spawn to StageRegistry / ChapterHooks)
				var spec = activeContext.spec;
				if (bossPhase == 0) {
					if (level.countAliveEnemies() > 0) return;
					bossPhase = 1;
					var spawnedBoss = stageRegistry.spawnBossForStage(level, spec);
					if (spawnedBoss != null) {
						bossSpawned = true;
						bossPhase = 2;
						level.bossBarActive = true;
						level.bossHpTheme = spec.bossHpTheme;
						if (spec.bossBgm.length > 0) level.bgmOverride = spec.bossBgm;
						bossWaveTimer.resetTime(240);
						return;
					} else {
						// Boss entity not yet registered in Wave 3 -> proceed cleanly to victory
						bossPhase = 3;
					}
				} else if (bossPhase == 2) {
					var bosses = level.findEntities(e -> e.type == EntityTypes.BOSS && e.faction == 1);
					if (bosses.length == 0) {
						bossPhase = 3;
						level.bossBarActive = false;
						level.bgmOverride = "";
					} else {
						if (bossWaveTimer.runToExpired()) {
							spawnWave(level, level.totalWaves, false, 8);
							bossWaveTimer.resetTime(level.rng.nextInt(540, 660));
						}
						return;
					}
				}
			}

			// Wave 2 EndlessRunner delegation (all 7 Endless chapters!)
			if (endless != null) {
				if (endless.updatePostFinalWave(level)) {
					level.currentWave = 0;
					level.endlessFlags = endless.flagsCompleted;
					spawnedFinalWave = false;
					waveTimer.resetTime(6 * LevelEngine.TPS);
				}
				return;
			}

			if (stageId == "mvz2:halloween_endless") {
				if (endlessIntermission == 0) {
					if (--endlessTimeout > 0 && level.countAliveEnemies() > 0) return;
					endlessIntermission = 150;
					level.playSound("huge_wave");
				} else if (--endlessIntermission == 0) {
					level.currentWave = 0;
					spawnedFinalWave = false;
					waveTimer.resetTime(6 * LevelEngine.TPS);
				}
				return;
			}

			if (level.countAliveEnemies() == 0) {
				victoryDelay++;
				if (victoryDelay == 1) {
					var clearSnd = (activeContext != null && activeContext.spec.clearSound.length > 0)
						? activeContext.spec.clearSound
						: (stageId == VanillaIDs.STAGE_HALLOWEEN_11 ? "final_item" : "win_music");
					level.playSound(clearSnd);
				}
				if (victoryDelay >= 45) {
					level.state = Victory;
					level.showBanner("STAGE CLEAR!", 300);
				}
			}
			return;
		}

		// 3. Pending huge-wave announcement delay (both Flag 1 Wave 10 and Final Wave!)
		if (waveAnnouncementDelay > 0) {
			waveAnnouncementDelay--;
			if (waveAnnouncementDelay == 0) {
				if (pendingIsFinalWave) {
					level.playSound("final_wave");
					level.showBanner("FINAL WAVE!", 90);
					level.artifactManager.onFinalWaveStart(level);
					if (areaState != null) AreaMechanics.onFinalWave(level, areaState);
					spawnWave(level, pendingWaveNum, true);
					spawnedFinalWave = true;
					endlessTimeout = 1800;
					if (endless != null) endless.onFinalWaveSpawned();
				} else {
					level.artifactManager.onHugeWave(level);
					if (areaState != null) AreaMechanics.onHugeWave(level, areaState);
					spawnWave(level, pendingWaveNum, true);
					waveTimer.resetTime(level.rng.nextInt(540, 690));
				}
			}
			return;
		}

		// 4. Advance wave timer with 1:1 WaveStageBehaviour.CheckWaveAdvancement (every 15t: 0 alive or <=50% HP after 10s!)
		waveTimer.run();
		if (level.currentWave > 0) {
			waveElapsedTicks++;
			if (waveElapsedTicks % 15 == 0 && waveTimer.frame > 30) {
				if (level.countAliveEnemies() == 0) {
					waveTimer.frame = 30;
				} else {
					var nextWaveIdx = level.currentWave + 1;
					var wpf = level.stage.wavesPerFlag > 0 ? level.stage.wavesPerFlag : 10;
					var nextIsHuge = (nextWaveIdx >= level.totalWaves) || (nextWaveIdx % wpf == 0);
					if (!nextIsHuge && waveElapsedTicks >= 300 && waveMaxHealth > 0) {
						var remHp = 0.0;
						for (e in level.entities) {
							if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1) {
								remHp += e.health + (e.mainArmor != null ? e.mainArmor.health : 0);
							}
						}
						if (remHp <= waveMaxHealth * 0.5) {
							waveTimer.frame = 30;
						}
					}
				}
			}
		}

		if (waveTimer.expired) {
			var nextWave = level.currentWave + 1;
			var wpf = level.stage.wavesPerFlag > 0 ? level.stage.wavesPerFlag : 10;
			var isFinal = (nextWave >= level.totalWaves);
			var isHuge = isFinal || (nextWave % wpf == 0);
			if (isHuge) {
				level.currentWave = nextWave;
				if (isFinal) level.hordeMusicActive = true;
				level.playSound("huge_wave");
				level.playSound("siren");
				level.showBanner("A HUGE WAVE OF ZOMBIES IS APPROACHING!", 100);
				pendingWaveNum = nextWave;
				pendingIsFinalWave = isFinal;
				waveAnnouncementDelay = 95;
			} else {
				level.currentWave = nextWave;
				if (nextWave == 1) {
					level.playSound("siren");
					level.showBanner("THE ZOMBIES ARE COMING...", 90);
				} else if (nextWave == 4 || nextWave == 8) {
					level.addStarshard(1);
					level.playSound("starshard_appear");
					level.showBanner("STARSHARD ACQUIRED! PRESS [E] TO EVOKE!", 90);
				}
				spawnWave(level, nextWave, false);
				waveTimer.resetTime(level.rng.nextInt(540, 690)); // 18-23s between waves
			}
		}
	}

	function spawnWave(level:LevelEngine, wave:Int, isFlagWave:Bool, ?budgetOverride:Int):Void {
		waveMaxHealth = 0.0;
		waveElapsedTicks = 0;

		var spawnMult = level.artifactManager != null ? level.artifactManager.getSpawnPointsMultiplier() : 1.0;
		var budget:Int = if (budgetOverride != null) {
			spawnMult == 1.0 ? budgetOverride : Std.int(Math.max(1, Math.round(budgetOverride * spawnMult)));
		} else if (endless != null) {
			EndlessRunner.calcWaveBudget(endless.flagsCompleted, wave, isFlagWave, spawnMult);
		} else {
			var baseB = isFlagWave ? 14 : Std.int(Math.max(1, Math.round(wave * 1.15)));
			spawnMult == 1.0 ? baseB : Std.int(Math.max(1, Math.round(baseB * spawnMult)));
		};

		if (level.stage.id.full == VanillaIDs.STAGE_HALLOWEEN_6) {
			redstoneChance += 10;
			thunderTimer.frame = Math.min(30, thunderTimer.frame);
			var ghost = level.spawnDefs.get(VanillaIDs.GHOST);
			var points = Math.max(1, budget * 2 + 1);
			while (points > 0) {
				var lane = level.rng.nextInt(0, level.maxLaneCount);
				var x = level.area.enemySpawnX - level.rng.nextRange(0, 3 * level.gridWidth);
				var enemy = level.spawn(VanillaIDs.GHOST, new Vec3(x, 0, level.getEntityLaneZ(lane)));
				if (enemy != null) {
					waveMaxHealth += enemy.maxHealth;
					if (level.rng.nextInt(0, 100) < redstoneChance) {
						enemy.setField("redstoneCarrier", true);
						redstoneChance = Std.int(Math.max(-15, redstoneChance - 125));
					}
				}
				points -= Math.max(1, ghost.spawnLevel);
			}
			return;
		}

		// Lead flag/huge waves with a Flag Zombie!
		if (isFlagWave) {
			var flagLane = level.rng.nextInt(0, level.maxLaneCount);
			spawnEnemyInLane(level, VanillaIDs.FLAG_ZOMBIE, flagLane, 0);
		}

		// Build eligible spawn pool from stages.xml + spawns.xml
		var pool:Array<SpawnEntryDefinition> = [];
		var weights:Array<Float> = [];
		for (sid in level.stage.spawnIds) {
			var entry = level.spawnDefs.get(sid.full);
			if (entry == null) continue;
			// Gradually introduce tougher armored zombies in later waves
			if (entry.spawnLevel >= 2 && wave < 3) continue;
			if (entry.spawnLevel >= 4 && wave < 6) continue;
			pool.push(entry);
			weights.push(entry.weightBase);
		}

		if (pool.length == 0) {
			spawnEnemyInLane(level, VanillaIDs.ZOMBIE, level.rng.nextInt(0, level.maxLaneCount), 0);
			if (minigames != null) minigames.onWaveSpawned(level, wave, isFlagWave);
			return;
		}

		var guard = 0;
		while (budget > 0 && guard < 40) {
			guard++;
			var chosen = level.rng.weightedPick(pool, weights);
			if (chosen == null) break;
			// Compact spawn X jitter (0..24px) so enemies enter the lawn promptly instead of queuing off-screen!
			var jitter = level.rng.nextInt(0, 24);
			if (chosen.spawnLevel > budget) {
				spawnEnemyInLane(level, VanillaIDs.ZOMBIE, level.rng.nextInt(0, level.maxLaneCount), jitter);
				budget -= 1;
			} else {
				var lane = level.rng.nextInt(0, level.maxLaneCount);
				spawnEnemyInLane(level, chosen.entityId.full, lane, jitter);
				budget -= Std.int(Math.max(1, chosen.spawnLevel));
			}
		}

		if (minigames != null) {
			minigames.onWaveSpawned(level, wave, isFlagWave);
		}
	}

	function spawnEnemyInLane(level:LevelEngine, entityId:String, lane:Int, xJitter:Float):Null<Entity> {
		var x = level.area.enemySpawnX + xJitter;
		var z = level.getEntityLaneZ(lane);
		var e = level.spawn(entityId, new Vec3(x, 0, z));
		if (e != null) {
			waveMaxHealth += e.maxHealth + (e.mainArmor != null ? e.mainArmor.maxHealth : 0);
			if (minigames != null) minigames.onEnemySpawned(level, e);
		}
		return e;
	}

	public function swingSword(level:LevelEngine, x:Float, projectedZ:Float):Void {
		if (minigames != null && minigames.activeKind == WhackAGhost) {
			minigames.whackAGhost.swingSword(level, x, projectedZ);
			return;
		}
		if (level.stage.id.full != VanillaIDs.STAGE_HALLOWEEN_6 || level.paused || level.state != Playing) return;
		level.playSound("swing");
		var target:Null<Entity> = null;
		for (enemy in level.entities) {
			if (enemy.removed || enemy.isDead || enemy.type != EntityTypes.ENEMY) continue;
			var bottom = enemy.position.y + enemy.position.z;
			if (Math.abs(x - enemy.position.x) > enemy.size.x * 0.5 + 16 || projectedZ < bottom - 16 || projectedZ > bottom + enemy.size.y + 16) continue;
			if (target == null || enemy.position.z < target.position.z) target = enemy;
		}
		if (target != null && target.takeDamage(new DamageInput(750)).fatal) target.remove();
	}
}
