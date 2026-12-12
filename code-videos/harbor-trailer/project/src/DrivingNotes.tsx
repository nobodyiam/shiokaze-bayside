import React, {useEffect, useState} from 'react';
import {AbsoluteFill, Sequence, interpolate, useCurrentFrame, useDelayRender} from 'remotion';
import barlow from '../../../../docs/fonts/barlow-condensed-800-italic.woff2';

type Props = {language: 'zh' | 'en'};

// Frame numbers in the 30 fps master. The end frame is exclusive.
const notes = [
  {from: 159, end: 264,
    zh: ['沿着前车的轮迹跑', '刹车距离更短'],
    en: ['Follow their tire tracks.', 'Stop sooner.']},
  {from: 294, end: 420,
    zh: ['水雾扑上哪半边风挡', '就看你怎么跟车'],
    en: ['They kick up the spray.', 'Your line decides where it hits.']},
  {from: 531, end: 642,
    zh: ['出洞左转时', '右侧积水会把车往外拽'],
    en: ['The road bends left.', 'Standing water pulls you right.']},
] as const;

const Note: React.FC<Props & {note: typeof notes[number]}> = ({language, note}) => {
  const frame = useCurrentFrame();
  const duration = note.end - note.from;
  const [cue, effect] = note[language];
  const english = language === 'en';
  const reveal = (delay: number) => interpolate(
    frame, [delay, delay + 7, duration - 9, duration - 1], [0, 1, 1, 0],
    {extrapolateLeft: 'clamp'},
  );
  const line = (opacity: number): React.CSSProperties => ({
    opacity,
    transform: `translateY(${12 * (1 - opacity)}px) skewX(${english ? 0 : -8}deg)`,
  });

  return (
    <AbsoluteFill>
      <AbsoluteFill style={{
        opacity: reveal(0),
        background: 'radial-gradient(ellipse 52% 32% at 12% 89%, rgba(3,10,19,.78), transparent)',
      }} />
      <div lang={english ? 'en' : 'zh-CN'} style={{
        position: 'absolute', left: 112, bottom: 94,
        fontFamily: english ? 'Barlow Condensed' : '"PingFang SC", "Noto Sans CJK SC", "Microsoft YaHei", sans-serif',
        fontWeight: english ? 800 : 600, fontStyle: english ? 'italic' : 'normal',
        lineHeight: english ? 1.05 : 1.24, letterSpacing: english ? 0.6 : 2,
        textShadow: '0 3px 10px rgba(0,0,0,.7)',
      }}>
        <div style={{...line(reveal(0)), fontSize: english ? 61 : 53, color: '#ffce88', marginBottom: 6}}>{cue}</div>
        <div style={{...line(reveal(4)), fontSize: english ? 74 : 68, color: '#fff5df'}}>{effect}</div>
      </div>
    </AbsoluteFill>
  );
};

const EnglishFont: React.FC = () => {
  const {delayRender, continueRender, cancelRender} = useDelayRender();
  const [handle] = useState(() => delayRender('Load Barlow Condensed'));
  useEffect(() => {
    const face = new FontFace('Barlow Condensed', `url("${barlow}")`, {weight: '800', style: 'italic'});
    face.load().then(() => {
      document.fonts.add(face);
      continueRender(handle);
    }).catch(cancelRender);
  }, [handle, continueRender, cancelRender]);
  return null;
};

export const DrivingNotes: React.FC<Props> = ({language}) => (
  <>
    {language === 'en' && <EnglishFont />}
    {notes.map(note => (
      <Sequence key={note.from} name={note[language][0]} from={note.from} durationInFrames={note.end - note.from}>
        <Note note={note} language={language} />
      </Sequence>
    ))}
  </>
);
